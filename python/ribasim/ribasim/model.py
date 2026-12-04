import datetime
import logging
import shutil
import warnings
from collections import Counter, defaultdict
from collections.abc import Generator
from os import PathLike
from pathlib import Path
from typing import Any, Self, cast

import geopandas as gpd
import numpy as np
import pandas as pd
import shapely
import tomli
import tomli_w
import xarray as xr
from matplotlib import pyplot as plt
from matplotlib.colors import to_rgba
from matplotlib.patches import Patch
from packaging import version
from pydantic import (
    DirectoryPath,
    Field,
    FilePath,
    field_serializer,
    field_validator,
    model_validator,
)

import ribasim
from ribasim.config import (
    Allocation,
    Basin,
    ContinuousControl,
    DiscreteControl,
    Experimental,
    FlowBoundary,
    FlowDemand,
    Interpolation,
    Junction,
    LevelBoundary,
    LevelDemand,
    LinearResistance,
    Logging,
    ManningResistance,
    Observation,
    Outlet,
    PidControl,
    Pump,
    Results,
    Solver,
    TabulatedRatingCurve,
    Terminal,
    UserDemand,
)
from ribasim.db_utils import _set_db_schema_version
from ribasim.geometry.link import LinkTable
from ribasim.geometry.node import NodeModel, NodeTable
from ribasim.input_base import (
    FileModel,
    ParentModel,
    SpatialTableModel,
    _init_context_var,
    context_file_loading,
    context_file_writing,
    init_context,
)
from ribasim.node_icons import NODE_ICON_BY_PASCAL
from ribasim.utils import (
    MissingOptionalModule,
    _concat,
    _link_lookup,
    _node_lookup,
    _node_lookup_numpy,
)
from ribasim.validation import link_neighbor_amount

try:
    import xugrid as _xugrid
except ImportError:
    _xugrid = MissingOptionalModule("xugrid")


logger = logging.getLogger(__name__)


class Model(FileModel, ParentModel):
    """The main class to represent a Ribasim model.

    It represents the toml file almost directly (same fields).
    """

    starttime: datetime.datetime
    endtime: datetime.datetime
    crs: str

    input_dir: Path = Field(default=Path("input"))
    results_dir: Path = Field(default=Path("results"))
    ribasim_version: str = Field(default_factory=lambda: ribasim.__version__)

    logging: Logging = Field(default_factory=Logging)
    solver: Solver = Field(default_factory=Solver)
    results: Results = Field(default_factory=Results)

    allocation: Allocation = Field(default_factory=Allocation)
    interpolation: Interpolation = Field(default_factory=Interpolation)

    experimental: Experimental = Field(default_factory=Experimental)

    basin: Basin = Field(default_factory=Basin)
    junction: Junction = Field(default_factory=Junction)
    continuous_control: ContinuousControl = Field(default_factory=ContinuousControl)
    discrete_control: DiscreteControl = Field(default_factory=DiscreteControl)
    flow_boundary: FlowBoundary = Field(default_factory=FlowBoundary)
    flow_demand: FlowDemand = Field(default_factory=FlowDemand)
    level_boundary: LevelBoundary = Field(default_factory=LevelBoundary)
    level_demand: LevelDemand = Field(default_factory=LevelDemand)
    linear_resistance: LinearResistance = Field(default_factory=LinearResistance)
    manning_resistance: ManningResistance = Field(default_factory=ManningResistance)
    observation: Observation = Field(default_factory=Observation)
    outlet: Outlet = Field(default_factory=Outlet)
    pid_control: PidControl = Field(default_factory=PidControl)
    pump: Pump = Field(default_factory=Pump)
    tabulated_rating_curve: TabulatedRatingCurve = Field(
        default_factory=TabulatedRatingCurve
    )
    terminal: Terminal = Field(default_factory=Terminal)
    user_demand: UserDemand = Field(default_factory=UserDemand)

    node: NodeTable = Field(default_factory=NodeTable)
    link: LinkTable = Field(default_factory=LinkTable)
    use_validation: bool = Field(default=True, exclude=True)

    @classmethod
    def allows_lazy(cls) -> bool:
        """Whether this FileModel allows lazy loading."""
        # We can't lazily load the Model itself as it needs
        # to read the TOML file to determine other filepaths.
        return False

    @classmethod
    def default_filepath(cls) -> Path:
        """Return the default filepath for this FileModel."""
        return Path("ribasim.toml")

    @field_validator("ribasim_version")
    @classmethod
    def _validate_ribasim_version(cls, v: str) -> str:
        """Validate the ribasim_version in the TOML and warn if it is newer than the Python package version."""
        try:
            toml_version = version.parse(v)
            package_version = version.parse(ribasim.__version__)

            if toml_version > package_version:
                warnings.warn(
                    f"The ribasim_version in the TOML file ({v}) is newer than "
                    f"the Python package version ({ribasim.__version__}). "
                    f"This may cause compatibility issues.",
                    UserWarning,
                    stacklevel=2,
                )
        except version.InvalidVersion:
            # If version parsing fails, just issue a general warning
            if v != ribasim.__version__:
                warnings.warn(
                    f"The Ribasim version in the TOML file ({v}) "
                    f"does not match the Python package version ({ribasim.__version__}). "
                    f"This may cause compatibility issues.",
                    UserWarning,
                    stacklevel=2,
                )

        return v

    @model_validator(mode="after")
    def _validate_time_window(self) -> Self:
        if self.starttime >= self.endtime:
            raise ValueError("The model starttime must be before the endtime.")
        return self

    @model_validator(mode="after")
    def _set_topology_crs(self) -> Self:
        self.link.df = self.link.df.set_geometry("geometry", crs=self.crs)
        self.node.df = self.node.df.set_geometry("geometry", crs=self.crs)
        return self

    def update_used_ids(self) -> None:
        """Update the used node and link IDs from the topology tables.

        This advances the counters used for automatic node and link ID generation
        after direct edits to ``model.node.df`` or ``model.link.df``. IDs that are
        no longer present in the topology tables are not removed from the counters.
        """
        self.node._update_used_ids()
        self.link._update_used_ids()

    def node_table(self):
        """Return the node table of the model."""
        warnings.warn("Use `model.node` instead", DeprecationWarning, stacklevel=2)
        return self.node

    @field_serializer("input_dir", "results_dir")
    def _serialize_path(self, path: Path) -> str:
        return path.as_posix()

    def model_post_init(self, __context: Any) -> None:
        # When serializing we exclude fields that are set to their default values
        # However, we always want to write `input_dir`, `results_dir`, and `ribasim_version`
        # By overriding `BaseModel.model_post_init` we can set them explicitly,
        # and enforce that they are always written.
        # Since migration runs on reading, the ribasim_version should be reset.
        with self._no_validate():
            self.ribasim_version = ribasim.__version__
        self.model_fields_set.update({"input_dir", "results_dir"})

        # Finally we add all NodeModel children to the model_fields_set,
        # so that they are always included in the repr and written to TOML when they have data.
        for attr, child in self._children().items():
            if isinstance(child, ParentModel):
                self.model_fields_set.add(attr)

    def __repr__(self) -> str:
        """Generate a succinct overview of the Model content.

        Skip "empty" NodeModel instances: when all dataframes are None.
        """
        content = ["ribasim.Model("]
        INDENT = "    "
        for field in self.model_fields_set:
            attr = getattr(self, field)
            if isinstance(attr, LinkTable):
                content.append(f"{INDENT}{field}=Link(...),")
            elif isinstance(attr, NodeTable):
                content.append(f"{INDENT}{field}=Node(...),")
            else:
                if isinstance(attr, NodeModel):
                    # Skip unused node types
                    continue
                content.append(f"{INDENT}{field}={attr!r},")

        content.append(")")
        return "\n".join(content)

    def _write_toml(self, fn: Path) -> Path:
        """
        Write the model data to a TOML file.

        Parameters
        ----------
        fn : FilePath
            The file path where the TOML file will be written.

        Returns
        -------
        Path
            The file path of the written TOML file.
        """
        content = self.model_dump(exclude_unset=True, exclude_none=True, by_alias=True)
        # Filter empty dicts (default Nodes)
        content = dict(filter(lambda x: x[1], content.items()))
        with fn.open("wb") as f:
            tomli_w.dump(content, f)
        return fn

    def _write(
        self,
        directory: DirectoryPath,
        internal: bool = True,
        external: bool = True,
    ) -> None:
        # We write all tables to a temporary GeoPackage with a dot prefix,
        # and at the end move this over the target file.
        # This does not throw a PermissionError if the file is open in QGIS.

        db_path = directory / ".database.gpkg"

        if internal:
            # avoid adding tables to existing model
            db_path.unlink(missing_ok=True)

            self.link.write()
            self.node.write()

            # Run after geopackage schema has been created
            _set_db_schema_version(db_path, ribasim.__schema_version__)

        for sub in self._nodes():
            sub.write(internal=internal, external=external)

        if internal:
            target = db_path.with_name("database.gpkg")
            # A program with the old database open, like QGIS, can leave a WAL or
            # journal file next to it. SQLite pairs these by file name, so it would
            # apply them to the new database and corrupt it. They are of no use once
            # the database is replaced, see "Unlinking or renaming a database file
            # while in use" in https://www.sqlite.org/howtocorrupt.html.
            for suffix in ("-wal", "-shm", "-journal"):
                try:
                    target.with_name(target.name + suffix).unlink(missing_ok=True)
                except PermissionError as e:
                    # Windows doesn't allow removing a file that is open elsewhere
                    raise PermissionError(
                        f"Cannot overwrite {target}, as another program has it open "
                        "for editing, like QGIS. Stop editing it there and try again."
                    ) from e
            shutil.move(db_path, target)

    def set_crs(self, crs: str) -> None:
        """Set the coordinate reference system of the data in the model.

        Parameters
        ----------
        crs : str
            Coordinate reference system, like "EPSG:4326" for WGS84 latitude longitude.
        """
        self._apply_crs_function("set_crs", crs)

    def to_crs(self, crs: str) -> None:
        # Set CRS of the tables to the CRS stored in the Model object
        self.set_crs(self.crs)
        self._apply_crs_function("to_crs", crs)

    def _apply_crs_function(self, function_name: str, crs: str) -> None:
        """Apply `function_name`, with `crs` as the first and only argument to all spatial tables."""
        getattr(self.link.df, function_name)(crs, inplace=True)
        getattr(self.node.df, function_name)(crs, inplace=True)
        for sub in self._nodes():
            for table in sub._tables():
                if isinstance(table, SpatialTableModel) and table.df is not None:
                    getattr(table.df, function_name)(crs, inplace=True)
        self.crs = crs

    def _remove_node_id(self, node_id: int) -> None:
        """Remove a node from the model.

        Data for this node ID is removed as well.

        This method is used for replacing nodes with the same ID,
        hence does not remove links or nodes listening to this node ID.

        Parameters
        ----------
        node_id : int
            The node ID to remove from the model
        """
        if node_id in self.node.df.index:
            # Remove from node table
            self.node.df = self.node.df.drop(node_id)

        if node_id in self.node._used_node_ids:
            self.node._used_node_ids.node_ids.remove(node_id)

        for sub in self._nodes():
            # Remove from data tables
            for table in sub._tables():
                if table.df is not None and "node_id" in table.df.columns:
                    table.df = table.df[table.df["node_id"] != node_id]
                    if table.df.empty:
                        table.df = None

    def remove_node(self, node_id: int) -> None:
        """Remove a node from the model, including connected links."""
        self._remove_node_id(node_id)
        self.link._remove_node_id(node_id)

    def _remove_dangling_listen_links(self, control_node_id: int) -> None:
        """Check if this control node still has control links. If not, remove all listen links.

        Args:
            control_node_id (int): The ID of the control node to check for dangling listen links.
        """
        has_remaining_control_links = (
            (self.link.df["link_type"] == "control")
            & (self.link.df["from_node_id"] == control_node_id)
        ).any()

        # If there are remaining control links, we keep the listen links.
        if has_remaining_control_links:
            return

        # There are no remaining control links, so we collect all listen links pointing to this control node
        listen_link_ids = self.link.df.index[
            (self.link.df["link_type"] == "listen")
            & (self.link.df["to_node_id"] == control_node_id)
        ].tolist()

        #  And remove them
        for listen_link_id in listen_link_ids:
            self.link._remove_link_id(listen_link_id)

    def remove_link(self, link_id: int) -> None:
        """Remove a link from the model."""
        if link_id not in self.link.df.index:
            return

        removed_link = self.link.df.loc[link_id]
        self.link._remove_link_id(link_id)

        if str(removed_link["link_type"]) != "control":
            return

        control_node_id = cast(int, removed_link["from_node_id"])
        self._remove_dangling_listen_links(control_node_id)

    def _nodes(self) -> Generator[NodeModel, None, None]:
        """Return all non-empty NodeModel instances."""
        for key in sorted(self.model_fields_set):
            attr = getattr(self, key)
            if isinstance(attr, NodeModel):
                yield attr

    @classmethod
    def read(
        cls, filepath: str | PathLike[str], internal: bool = True, external: bool = True
    ) -> Self:
        """Read a model from a TOML file.

        Parameters
        ----------
        filepath : str | PathLike[str]
            The path to the TOML file.
        internal : bool, optional
            Load data from the database. Default is True.
        external : bool, optional
            Load data from the NetCDF input files. Default is True.
        """
        if not Path(filepath).is_file():
            raise FileNotFoundError(f"File '{filepath}' does not exist.")

        with init_context(
            {
                "internal": internal,
                "external": external,
                "directory": Path(filepath).parent,
            }
        ):
            # ty: ignore[missing-argument]
            return cls(filepath=Path(filepath).name)

    def write(
        self,
        filepath: str | PathLike[str],
        toml: bool = True,
        internal: bool = True,
        external: bool = True,
    ) -> Path:
        """Write the contents of the model to disk and save it as a TOML configuration file.

        If ``filepath.parent`` does not exist, it is created before writing.

        Parameters
        ----------
        filepath : str | PathLike[str]
            A file path with .toml extension.
        toml : bool, optional
            Write the TOML configuration file. Default is True.
        internal : bool, optional
            Write the database. Default is True.
        external : bool, optional
            Write the NetCDF input files. Default is True.
        """
        self.ensure_listen_links()

        if self.use_validation:
            self._validate_model()

        filepath = Path(filepath)
        if not filepath.suffix == ".toml":
            raise ValueError(f"Filepath '{filepath}' is not a .toml file.")
        self.filepath = filepath

        context_file_writing.set({})
        directory = filepath.parent / self.input_dir
        directory.mkdir(parents=True, exist_ok=True)
        context_file_writing.get()["directory"] = directory

        self._write(directory, internal=internal, external=external)
        if toml:
            self._write_toml(filepath)

        context_file_writing.set({})
        return filepath

    def _collect_listen_link_pairs(self) -> pd.DataFrame:
        """Collect all (from_node_id, to_node_id) pairs that require listen links.

        Scans PidControl static/time tables and ContinuousControl/DiscreteControl
        variable tables for ``listen_node_id`` references and returns a deduplicated
        DataFrame with columns ``from_node_id`` (the listened-to node) and
        ``to_node_id`` (the control node).
        """
        tables = (
            self.pid_control.static.df,
            self.pid_control.time.df,
            self.continuous_control.variable.df,
            self.discrete_control.variable.df,
        )

        parts: list[pd.DataFrame] = []
        for table in tables:
            if table is None:
                continue
            pairs = table[["node_id", "listen_node_id"]].dropna().drop_duplicates()
            pairs = pairs.astype(np.int32)
            pairs.columns = pd.Index(["to_node_id", "from_node_id"])
            parts.append(pairs)

        if not parts:
            return pd.DataFrame(
                data={
                    "from_node_id": pd.Series([], dtype=np.int32),
                    "to_node_id": pd.Series([], dtype=np.int32),
                }
            )

        return _concat(parts).drop_duplicates()

    def ensure_listen_links(self) -> None:
        """Add any missing listen links inferred from control-node tables.

        Compares the pairs from :meth:`_collect_listen_link_pairs` against links
        already present in the link table and appends missing listen links with
        straight-line geometries.
        """
        listen_pairs = self._collect_listen_link_pairs()
        if listen_pairs.empty:
            return

        df_link = self.link.df
        node = self.node.df

        existing_listen_pairs = (
            df_link.loc[
                df_link["link_type"] == "listen",
                ["from_node_id", "to_node_id"],
            ]
            .drop_duplicates()
            .reset_index(drop=True)
        )

        missing_pairs = listen_pairs.merge(
            existing_listen_pairs,
            on=["from_node_id", "to_node_id"],
            how="left",
            indicator=True,
        )
        missing_pairs = missing_pairs[missing_pairs["_merge"] == "left_only"]
        if missing_pairs.empty:
            return
        missing_pairs = missing_pairs[["from_node_id", "to_node_id"]].reset_index(
            drop=True
        )

        node_geometry = node["geometry"]
        from_node_ids = missing_pairs["from_node_id"]
        to_node_ids = missing_pairs["to_node_id"]
        for node_ids, role in ((from_node_ids, "source"), (to_node_ids, "control")):
            unknown_node_ids = node_ids[~node_ids.isin(node_geometry.index)]
            if not unknown_node_ids.empty:
                raise ValueError(
                    f"Listen {role} node_id {unknown_node_ids.iloc[0]} does not exist in Node table."
                )
        include_z = bool(node_geometry.has_z.any())
        geometry = shapely.linestrings(
            np.stack(
                [
                    shapely.get_coordinates(
                        node_geometry.loc[node_ids].to_numpy(), include_z=include_z
                    )
                    for node_ids in (from_node_ids, to_node_ids)
                ],
                axis=1,
            )
        )

        new_link_ids: list[int] = []
        for _ in range(len(missing_pairs)):
            new_link_id = self.link._used_link_ids.new_id()
            self.link._used_link_ids.add(new_link_id)
            new_link_ids.append(new_link_id)
        table_to_append = gpd.GeoDataFrame(
            data={
                "from_node_id": missing_pairs["from_node_id"].to_numpy(np.int32),
                "to_node_id": missing_pairs["to_node_id"].to_numpy(np.int32),
                "link_type": ["listen"] * len(missing_pairs),
                "name": [""] * len(missing_pairs),
            },
            geometry=geometry,
            crs=df_link.crs,
            index=pd.Index(new_link_ids, name="link_id"),
        )

        with self.link._no_validate():
            self.link.df = _concat([df_link, table_to_append])

    def _validate_model(self) -> None:
        """Validate that all nodes satisfy their neighbor-count bounds for every link type.

        Also validates that node_ids in data tables are consistent with the Node table.
        """
        df_link = self.link.df
        df_node = self.node.df

        df_graph = df_link
        # Join df_link with df_node to get to_node_type
        df_graph = df_graph.join(
            df_node[["node_type"]], on="from_node_id", how="left", rsuffix="_from"
        )
        df_graph = df_graph.rename(columns={"node_type": "from_node_type"})

        df_graph = df_graph.join(
            df_node[["node_type"]], on="to_node_id", how="left", rsuffix="_to"
        )
        df_graph = df_graph.rename(columns={"node_type": "to_node_type"})

        for link_type, bounds in link_neighbor_amount.items():
            if not self._has_valid_neighbor_amount(
                df_graph, bounds, link_type, df_node["node_type"]
            ):
                raise ValueError(
                    f"Minimum {link_type} inneighbor or outneighbor unsatisfied"
                )

        self._validate_junction_groups(df_graph, df_node["node_type"])

        for node_model in self._nodes():
            node_model._validate_node_ids()

    def _validate_junction_groups(
        self, df_graph: pd.DataFrame, nodes: pd.Series
    ) -> None:
        """Validate the connected groups of Junctions, ignoring the direction of the links.

        The Junctions must form a tree, together with the Basin if the group has exactly one
        Basin as a neighbor. Such a group connects each other neighbor to that Basin, so its
        Junctions need at least two links, and the links to the Basin may not exist yet.
        The Junctions of other groups connect their upstream with their downstream nodes,
        so they need at least one of both.
        """
        node_types = cast(dict[int, str], nodes.to_dict())
        # The Junction nodes with rows in the static table stay in the simulation
        junction_ids = {
            i for i, node_type in node_types.items() if node_type == "Junction"
        } - self.junction._routed_node_ids()
        if not junction_ids:
            return

        df_flow = df_graph.loc[df_graph["link_type"] == "flow"]
        links = list(
            zip(
                df_flow["from_node_id"].tolist(),
                df_flow["to_node_id"].tolist(),
                strict=True,
            )
        )
        junction_links: dict[int, list[tuple[int, int]]] = defaultdict(list)
        for link in links:
            for node_id in set(link) & junction_ids:
                junction_links[node_id].append(link)

        errors = []
        existing_links = set(links)
        visited: set[int] = set()
        for start_id in sorted(junction_ids):
            if start_id in visited:
                continue
            group = {start_id}
            group_links: set[tuple[int, int]] = set()
            stack = [start_id]
            while stack:
                for link in junction_links[stack.pop()]:
                    group_links.add(link)
                    for node_id in set(link) & (junction_ids - group):
                        group.add(node_id)
                        stack.append(node_id)
            visited |= group

            n_in = Counter(to_id for _, to_id in group_links)
            n_out = Counter(from_id for from_id, _ in group_links)
            basin_ids = {
                node_id
                for link in group_links
                for node_id in link
                if node_types[node_id] == "Basin"
            }
            has_one_basin = len(basin_ids) == 1
            if has_one_basin:
                errors.extend(
                    f"Junction #{node_id} must have at least 2 flow links."
                    for node_id in sorted(group)
                    if n_in[node_id] + n_out[node_id] < 2
                )
            else:
                errors.extend(
                    f"Junction #{node_id} must have at least 1 flow inneighbor and 1 flow outneighbor, since its Junction group does not have exactly one Basin as a neighbor."
                    for node_id in sorted(group)
                    if n_in[node_id] < 1 or n_out[node_id] < 1
                )

            tree_ids = group | basin_ids if has_one_basin else group
            n_tree_links = sum(
                from_id in tree_ids and to_id in tree_ids
                for from_id, to_id in group_links
            )
            if n_tree_links != len(tree_ids) - 1:
                errors.append(
                    f"The links of the Junction group {sorted(group)} must form a tree, without cycles."
                )
            if not has_one_basin:
                continue

            basin_id = next(iter(basin_ids))
            for from_id, to_id in sorted(group_links):
                if from_id in tree_ids and to_id in tree_ids:
                    continue
                link = (from_id, basin_id) if to_id in group else (basin_id, to_id)
                if link in existing_links:
                    errors.append(
                        f"Junction group connects node #{link[0]} to node #{link[1]} through multiple links."
                    )
                elif (link[1], link[0]) in existing_links and "UserDemand" not in (
                    node_types[from_id],
                    node_types[to_id],
                ):
                    errors.append(
                        f"Junction group connects nodes #{link[0]} and #{link[1]} in both directions, which is only allowed for UserDemand."
                    )
                existing_links.add(link)

        if errors:
            raise ValueError("\n".join(errors))

    def _has_valid_neighbor_amount(
        self,
        df_graph: pd.DataFrame,
        link_amount: dict[str, list[int]],
        link_type: str,
        nodes: pd.Series,
    ) -> bool:
        """Check if the neighbor amount of the two nodes connected by the given link meet the minimum requirements."""
        is_valid = True

        # filter graph by link type
        df_graph = df_graph.loc[df_graph["link_type"] == link_type]

        # count occurrence of "from_node" which reflects the number of outneighbors
        from_node_count = (
            df_graph.groupby("from_node_id").size().reset_index(name="from_node_count")
        )

        # append from_node_count column to from_node_id and from_node_type
        from_node_info = (
            df_graph[["from_node_id", "from_node_type"]]
            .drop_duplicates()
            .merge(from_node_count, on="from_node_id", how="left")
        )
        from_node_info = from_node_info[
            ["from_node_id", "from_node_count", "from_node_type"]
        ]

        # add the node that is not the upstream of any other nodes
        from_node_info = self._add_source_sink_node(nodes, from_node_info, "from")

        # vectorized check for outneighbor minimum
        if not from_node_info.empty:
            min_out = from_node_info["from_node_type"].map(
                lambda t: link_amount[cast(str, t)][2]
            )
            violations = from_node_info[from_node_info["from_node_count"] < min_out]
            for row in violations.itertuples():
                is_valid = False
                logger.error(
                    f"Node {row.from_node_id} must have at least {link_amount[cast(str, row.from_node_type)][2]} outneighbor(s) (got {row.from_node_count})"
                )

        # count occurrence of "to_node" which reflects the number of inneighbors
        to_node_count = (
            df_graph.groupby("to_node_id").size().reset_index(name="to_node_count")
        )

        # append to_node_count column to result
        to_node_info = (
            df_graph[["to_node_id", "to_node_type"]]
            .drop_duplicates()
            .merge(to_node_count, on="to_node_id", how="left")
        )
        to_node_info = to_node_info[["to_node_id", "to_node_count", "to_node_type"]]

        # add the node that is not the downstream of any other nodes
        to_node_info = self._add_source_sink_node(nodes, to_node_info, "to")

        # vectorized check for inneighbor minimum
        if not to_node_info.empty:
            min_in = to_node_info["to_node_type"].map(
                lambda t: link_amount[cast(str, t)][0]
            )
            violations = to_node_info[to_node_info["to_node_count"] < min_in]
            for row in violations.itertuples():
                is_valid = False
                logger.error(
                    f"Node {row.to_node_id} must have at least {link_amount[cast(str, row.to_node_type)][0]} inneighbor(s) (got {row.to_node_count})"
                )

        return is_valid

    def _add_source_sink_node(
        self, nodes, node_info: pd.DataFrame, direction: str
    ) -> pd.DataFrame:
        """Return nodes missing from `direction`_node_id the link table."""
        id_col = f"{direction}_node_id"
        present_ids = set(node_info[id_col].to_numpy())
        new_rows = [
            {
                id_col: nodes.index[i],
                f"{direction}_node_count": 0,
                f"{direction}_node_type": node,
            }
            for i, node in enumerate(nodes)
            if nodes.index[i] not in present_ids
        ]
        if new_rows:
            node_info = _concat([node_info, pd.DataFrame(new_rows)], ignore_index=True)
        return node_info

    @classmethod
    def _load(cls, filepath: Path | None) -> dict[str, object]:
        context_file_loading.set({})

        if filepath is not None and filepath.is_file():
            with filepath.open("rb") as f:
                config = tomli.load(f)

            config["filepath"] = filepath  # make sure we store the whole filepath
            directory = filepath.parent / config["input_dir"]
            context_file_loading.get()["directory"] = directory
            context = _init_context_var.get()
            assert context is not None
            context["directory"] = directory

            db_path = directory / "database.gpkg"
            if not db_path.is_file():
                raise FileNotFoundError(f"Database file '{db_path}' does not exist.")
            context_file_loading.get()["database"] = db_path

            return config
        else:
            return {}

    @model_validator(mode="after")
    def _reset_contextvar(self) -> Self:
        # Drop database info
        context_file_loading.set({})
        return self

    @property
    def database_path(self) -> FilePath | None:
        """
        Get the path to the database file.

        Returns
        -------
        FilePath | None
            The path to the database file.
        """
        if self.filepath:
            return self.filepath.parent / self.input_dir / "database.gpkg"
        return None

    @property
    def toml_path(self) -> FilePath:
        """
        Get the path to the TOML file if it exists.

        Raises
        ------
        FileNotFoundError
            If the model has not been written to disk.

        Returns
        -------
        FilePath
            The path to the TOML file.
        """
        if self.filepath is None:
            raise FileNotFoundError("Model must be written to disk.")
        return Path(self.filepath)

    @property
    def results_path(self) -> DirectoryPath:
        """
        Get the path to the results directory if it exists.

        This checks for the presence of required result files in the directory.

        Raises
        ------
        FileNotFoundError
            If any of the required result files are missing.

        Returns
        -------
        DirectoryPath
            The path to the results directory.
        """
        toml_path = self.toml_path
        results_dir = toml_path.parent / self.results_dir
        # This only checks results that are always written.
        # Some results like allocation_flow are optional.
        filenames = ["basin_state.nc", "basin.nc", "flow.nc"]
        for filename in filenames:
            if not (results_dir / filename).is_file():
                raise FileNotFoundError(
                    f"Cannot find {filename} in '{results_dir}', "
                    "perhaps the model needs to be run first."
                )
        return results_dir

    def _plot_areas(self, ax, zorder=None) -> tuple[list[Patch], list[str]]:
        """Plot the Basin and FlowBoundary areas, filled in their node icon color."""
        handles: list[Patch] = []
        labels: list[str] = []
        for node_type, area in (
            ("Basin", self.basin.area),
            ("FlowBoundary", self.flow_boundary.area),
        ):
            if area.df is None or area.df.empty:
                continue
            color = NODE_ICON_BY_PASCAL[node_type].color
            facecolor = to_rgba(color, 0.15)
            edgecolor = to_rgba(color)
            area.df.plot(
                ax=ax,
                zorder=zorder,
                facecolor=facecolor,
                edgecolor=edgecolor,
                linewidth=0.5,
            )
            handles.append(
                Patch(facecolor=facecolor, edgecolor=edgecolor, linewidth=0.5)
            )
            labels.append(f"{node_type} area")
        return handles, labels

    def plot(
        self,
        ax=None,
        indicate_subnetworks: bool = True,
        indicate_areas: bool = True,
        aspect_ratio_bound: float = 0.33,
        legend: bool = True,
    ) -> Any:
        """Plot the nodes, links, areas and allocation networks of the model.

        Parameters
        ----------
        ax : matplotlib.pyplot.Artist
            Axes on which to draw the plot.
        indicate_subnetworks : bool
            Whether to indicate subnetworks with a convex hull backdrop.
        indicate_areas : bool
            Whether to draw the Basin and FlowBoundary areas in the background.
        aspect_ratio_bound : float
            The maximal aspect ratio in (0,1). The smaller this number, the further the figure
            shape is allowed to be from a square
        legend : bool
            Whether to add a legend of the node types, link types and areas.

        Returns
        -------
        ax : matplotlib.pyplot.Artist
            Axis on which the plot is drawn.
        """
        if ax is None:
            _, ax = plt.subplots()
            ax.axis("off")

        self.ensure_listen_links()
        node = self.node
        self.link.plot(ax=ax, zorder=2)
        node.plot(ax=ax, zorder=3)

        handles, labels = ax.get_legend_handles_labels()

        if indicate_areas:
            handles_areas, labels_areas = self._plot_areas(ax=ax, zorder=0)
            handles += handles_areas
            labels += labels_areas

        if indicate_subnetworks:
            (
                handles_subnetworks,
                labels_subnetworks,
            ) = node.plot_allocation_networks(ax=ax, zorder=1)
            handles += handles_subnetworks
            labels += labels_subnetworks

        if legend:
            ax.legend(handles, labels, loc="center left", bbox_to_anchor=(1, 0.5))

        # Enforce aspect ratio bound
        xlim = ax.get_xlim()
        ylim = ax.get_ylim()
        xsize = xlim[1] - xlim[0]
        ysize = ylim[1] - ylim[0]

        if ysize < aspect_ratio_bound * xsize:
            y_mid = (ylim[0] + ylim[1]) / 2
            ysize_new = aspect_ratio_bound * xsize
            ax.set_ylim(y_mid - ysize_new / 2, y_mid + ysize_new / 2)
        elif xsize < aspect_ratio_bound * ysize:
            x_mid = (xlim[0] + xlim[1]) / 2
            xsize_new = aspect_ratio_bound * ysize
            ax.set_xlim(x_mid - xsize_new / 2, x_mid + xsize_new / 2)

        return ax

    def to_xugrid(self, add_flow: bool = False, add_allocation: bool = False):
        """Convert the network to a `xugrid.UgridDataset`.

        Either the flow or the allocation data can be added, but not both simultaneously.
        This method will throw `ImportError` if the optional dependency `xugrid` isn't installed.

        Parameters
        ----------
        add_flow : bool
            add flow results (Optional, defaults to False)
        add_allocation : bool
            add allocation results (Optional, defaults to False)
        """
        if add_flow and add_allocation:
            raise ValueError("Cannot add both allocation and flow results.")

        xugrid = cast(Any, _xugrid)

        node_df = self.node.df

        # We assume only the flow network is of interest.
        link_df = self.link.df[self.link.df.link_type == "flow"]

        node_id = node_df.index.to_numpy()
        link_id = link_df.index.to_numpy()
        from_node_id = link_df.from_node_id.to_numpy()
        to_node_id = link_df.to_node_id.to_numpy()
        node_lookup = _node_lookup_numpy(node_id)

        grid = xugrid.Ugrid1d(
            node_x=node_df.geometry.x.to_numpy(),
            node_y=node_df.geometry.y.to_numpy(),
            fill_value=-1,
            edge_node_connectivity=np.column_stack(
                (
                    node_lookup.loc[from_node_id],
                    node_lookup.loc[to_node_id],
                )
            ),
            name="ribasim",
            crs=node_df.crs,
        )

        link_dim = grid.edge_dimension
        node_dim = grid.node_dimension

        uds = xugrid.UgridDataset(None, grid)
        uds = uds.assign_coords(node_id=(node_dim, node_id))
        uds = uds.assign_coords(link_id=(link_dim, link_id))
        uds = uds.assign_coords(from_node_id=(link_dim, from_node_id))
        uds = uds.assign_coords(to_node_id=(link_dim, to_node_id))

        if add_flow:
            uds = self._add_flow(uds)
        elif add_allocation:
            uds = self._add_allocation(uds)

        return uds

    def _add_flow(self, uds):
        basin_path = self.results_path / "basin.nc"
        flow_path = self.results_path / "flow.nc"
        basin_df = xr.open_dataset(basin_path).to_dataframe().reset_index()
        flow_df = xr.open_dataset(flow_path).to_dataframe().reset_index()

        # add the xugrid dimension indices to the dataframes
        link_dim = uds.grid.edge_dimension
        node_dim = uds.grid.node_dimension
        node_lookup = _node_lookup(uds)
        link_lookup = _link_lookup(uds)
        flow_df[link_dim] = link_lookup[flow_df["link_id"]].to_numpy()
        basin_df[node_dim] = node_lookup[basin_df["node_id"]].to_numpy()

        # add flow results to the UgridDataset
        flow_da = flow_df.set_index(["time", link_dim])["flow_rate"].to_xarray()
        uds[flow_da.name] = flow_da

        # add basin results to the UgridDataset
        basin_df.drop(columns=["node_id"], inplace=True)
        basin_ds = basin_df.set_index(["time", node_dim]).to_xarray()

        for var_name, da in basin_ds.data_vars.items():
            uds[var_name] = da

        return uds

    def _add_allocation(self, uds):
        alloc_flow_path = self.results_path / "allocation_flow.nc"

        if not alloc_flow_path.is_file():
            raise FileNotFoundError(
                f"Cannot find '{alloc_flow_path}', "
                "perhaps the model needs to be run first, or allocation is not used."
            )

        alloc_flow_ds = xr.open_dataset(alloc_flow_path)
        alloc_flow_df = (
            alloc_flow_ds[["flow_rate", "demand_priority"]].to_dataframe().reset_index()
        )

        # add the xugrid link dimension index to the dataframe
        link_dim = uds.grid.edge_dimension
        link_lookup = _link_lookup(uds)
        alloc_flow_df[link_dim] = link_lookup[alloc_flow_df["link_id"]].to_numpy()

        # "flow_rate_allocated" is the sum of all allocated flow rates over the demand priorities
        uds["flow_rate_allocated"] = (
            alloc_flow_df.groupby(["time", link_dim])["flow_rate"].sum().to_xarray()
        )

        return uds
