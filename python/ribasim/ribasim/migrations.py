from geopandas import GeoDataFrame
from pandas import DataFrame

# On each breaking change, increment the __schema_version__


def _rename_column(df, from_colname, to_colname):
    """Rename a column, ensuring we don't end up with two of the same name."""
    # If a column has a default value, or is nullable, they are always added.
    # Remove that column first, then rename the old column.
    if to_colname in df.columns and from_colname not in df.columns:
        return df
    if from_colname not in df.columns:
        return df
    df.drop(columns=to_colname, inplace=True, errors="ignore")
    df.rename(columns={from_colname: to_colname}, inplace=True, errors="raise")
    return df


def check_inactive(df: DataFrame, name: str):
    """Check that inactive nodes are not present in the series, as removing them would alter model behavior."""
    if "active" not in df.columns:
        return
    nodes = df["node_id"][~df["active"].isin([True, None])].tolist()
    if len(nodes) > 0:
        raise ValueError(
            f"Inactive node(s) with node_id {nodes} in {name} cannot be migrated automatically, and should either be removed, or the respective attribute set to zero in the case of flows, or infinity in the case of resistance."
        )


def nodeschema_migration(gdf: GeoDataFrame, schema_version: int) -> GeoDataFrame:
    if schema_version == 0 and "node_id" in gdf.columns:
        assert gdf["node_id"].is_unique, "Node IDs have to be unique."
        gdf.set_index("node_id", inplace=True)
    if schema_version < 10:
        _rename_column(gdf, "source_priority", "route_priority")
    return gdf


def linkschema_migration(gdf: GeoDataFrame, schema_version: int) -> GeoDataFrame:
    if schema_version == 0:
        gdf.drop(columns="from_node_type", inplace=True, errors="ignore")
    if schema_version == 0:
        gdf.drop(columns="to_node_type", inplace=True, errors="ignore")
    if "edge_id" in gdf.columns and schema_version == 0:
        assert gdf["edge_id"].is_unique, "Link IDs have to be unique."
        gdf.set_index("edge_id", inplace=True)
    if schema_version < 3 and "subnetwork_id" in gdf.columns:
        gdf.drop(columns="subnetwork_id", inplace=True, errors="ignore")
    if schema_version < 4 and gdf.index.name == "edge_id":
        gdf.index.rename("link_id", inplace=True)
    if schema_version < 4 and "edge_type" in gdf.columns:
        _rename_column(gdf, "edge_type", "link_type")
    return gdf


def basinstaticschema_migration(df: DataFrame, schema_version: int) -> DataFrame:
    if schema_version == 0:
        df.drop(columns="urban_runoff", inplace=True, errors="ignore")
    if schema_version < 7 and "surface_runoff" not in df.columns:
        df["surface_runoff"] = None
    return df


def basintimeschema_migration(df: DataFrame, schema_version: int) -> DataFrame:
    if schema_version == 0:
        df.drop(columns="urban_runoff", inplace=True, errors="ignore")
    if schema_version < 7 and "surface_runoff" not in df.columns:
        df["surface_runoff"] = None
    return df


def continuouscontrolvariableschema_migration(
    df: DataFrame, schema_version: int
) -> DataFrame:
    if schema_version == 0:
        df.drop(columns="listen_node_type", inplace=True, errors="ignore")
    if schema_version < 12:
        _rename_column(df, "look_ahead", "time_shift")
    return df


def discretecontrolvariableschema_migration(
    df: DataFrame, schema_version: int
) -> DataFrame:
    if schema_version == 0:
        df.drop(columns="listen_node_type", inplace=True, errors="ignore")
    if schema_version < 12:
        _rename_column(df, "look_ahead", "time_shift")
    return df


def pidcontrolstaticschema_migration(df: DataFrame, schema_version: int) -> DataFrame:
    if schema_version == 0:
        df.drop(columns="listen_node_type", inplace=True, errors="ignore")
    if schema_version < 9:
        check_inactive(df, name="PidControl / static")
        df.drop(columns="active", inplace=True, errors="ignore")
    return df


def _migrate_allocation_controlled(df: DataFrame) -> DataFrame:
    """Migrate control_state='Ribasim.allocation' to allocation_controlled=True."""
    if "control_state" in df.columns:
        mask = df["control_state"] == "Ribasim.allocation"
        df["allocation_controlled"] = None
        df.loc[mask, "allocation_controlled"] = True
        # For rows with Ribasim.allocation and no other control states for that node,
        # clear the control_state; for rows that had it alongside other states, rename it
        has_other_states = df.groupby("node_id")["control_state"].transform(
            lambda x: (
                (x != "Ribasim.allocation").any() & (x == "Ribasim.allocation").any()
            )
        )
        # Rename "Ribasim.allocation" to "allocation" where there are multiple control states
        df.loc[mask & has_other_states, "control_state"] = "allocation"
        # Clear control_state where it was the only state
        df.loc[mask & ~has_other_states, "control_state"] = None
    else:
        df["allocation_controlled"] = None
    return df


def outletstaticschema_migration(df: DataFrame, schema_version: int) -> DataFrame:
    if schema_version < 2:
        _rename_column(df, "min_crest_level", "min_upstream_level")
    if schema_version < 9:
        check_inactive(df, name="Outlet / static")
        df.drop(columns="active", inplace=True, errors="ignore")
    if schema_version < 11:
        _migrate_allocation_controlled(df)
    return df


for node_type in ["UserDemand", "LevelDemand", "FlowDemand"]:
    for table_type in ["static", "time"]:
        if table_type == "static" and node_type == "UserDemand":
            continue  # see below

        def migration_func(
            df: DataFrame,
            schema_version: int,
            node_type: str = node_type,
            table_type: str = table_type,
        ) -> DataFrame:
            if schema_version < 4:
                df.rename(columns={"priority": "demand_priority"}, inplace=True)
            return df

        globals()[f"{node_type.lower()}{table_type}schema_migration"] = migration_func


def discretecontrolconditionschema_migration(
    df: DataFrame, schema_version: int
) -> DataFrame:
    if schema_version < 5:
        n_rows = len(df)
        df["time"] = None
        df["condition_id"] = range(1, n_rows + 1)
    if schema_version < 8:
        df["threshold_low"] = None
        df.rename(columns={"greater_than": "threshold_high"}, inplace=True)
    return df


def discretecontrollogicschema_migration(
    df: DataFrame, schema_version: int
) -> DataFrame:
    if schema_version < 11 and "control_state" in df.columns:
        df["control_state"] = df["control_state"].replace(
            "Ribasim.allocation", "allocation"
        )
    return df


def basinprofileschema_migration(df: DataFrame, schema_version: int) -> DataFrame:
    if schema_version < 6:
        df["storage"] = None
    return df


def pumpstaticschema_migration(df: DataFrame, schema_version: int) -> DataFrame:
    if schema_version < 9:
        check_inactive(df, name="Pump / static")
        df.drop(columns="active", inplace=True, errors="ignore")
    if schema_version < 11:
        df = _migrate_allocation_controlled(df)
    return df


def levelboundarystaticschema_migration(
    df: DataFrame, schema_version: int
) -> DataFrame:
    if schema_version < 9:
        check_inactive(df, name="LevelBoundary / static")
        df.drop(columns="active", inplace=True, errors="ignore")
    return df


def flowboundarystaticschema_migration(df: DataFrame, schema_version: int) -> DataFrame:
    if schema_version < 9:
        check_inactive(df, name="FlowBoundary / static")
        df.drop(columns="active", inplace=True, errors="ignore")
    return df


def linearresistancestaticschema_migration(
    df: DataFrame, schema_version: int
) -> DataFrame:
    if schema_version < 9:
        check_inactive(df, name="LinearResistance / static")
        df.drop(columns="active", inplace=True, errors="ignore")
    return df


def manningresistancestaticschema_migration(
    df: DataFrame, schema_version: int
) -> DataFrame:
    if schema_version < 9:
        check_inactive(df, name="ManningResistance / static")
        df.drop(columns="active", inplace=True, errors="ignore")
    return df


def tabulatedratingcurvestaticschema_migration(
    df: DataFrame, schema_version: int
) -> DataFrame:
    if schema_version < 9:
        check_inactive(df, name="TabulatedRatingCurve / static")
        df.drop(columns="active", inplace=True, errors="ignore")
    if schema_version < 11:
        df = _migrate_allocation_controlled(df)
    return df


def userdemandstaticschema_migration(df: DataFrame, schema_version: int) -> DataFrame:
    if schema_version < 4:
        df.rename(columns={"priority": "demand_priority"}, inplace=True)
    if schema_version < 9:
        check_inactive(df, name="UserDemand / static")
        df.drop(columns="active", inplace=True, errors="ignore")
    return df
