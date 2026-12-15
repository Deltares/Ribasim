from datetime import datetime

import numpy as np
from ribasim.config import Experimental, Solver
from ribasim.geometry.node import Node
from ribasim.model import Model
from ribasim.nodes import (
    basin,
    flow_boundary,
    junction,
    level_boundary,
    linear_resistance,
    manning_resistance,
    pid_control,
    pump,
    tabulated_rating_curve,
    user_demand,
)
from shapely.geometry import Point


def linear_resistance_model() -> Model:
    """Set up a minimal model which uses a linear_resistance node."""
    model = Model(
        starttime=datetime(2020, 1, 1),
        endtime=datetime(2021, 1, 1),
        crs="EPSG:28992",
        experimental=Experimental(concentration=True),
    )

    model.basin.add(
        Node(1, Point(0, 0), subnetwork_id=1),
        [basin.Profile(area=100.0, level=[0.0, 10.0]), basin.State(level=[10.0])],
    )
    model.linear_resistance.add(
        Node(2, Point(1, 0), subnetwork_id=1),
        [linear_resistance.Static(resistance=[5e4], max_flow_rate=[6e-5])],
    )
    model.level_boundary.add(
        Node(3, Point(2, 0), subnetwork_id=1), [level_boundary.Static(level=[5.0])]
    )

    model.link.add(
        model.basin[1],
        model.linear_resistance[2],
    )
    model.link.add(
        model.linear_resistance[2],
        model.level_boundary[3],
    )

    return model


def rating_curve_model() -> Model:
    """Set up a minimal model which uses a tabulated_rating_curve node."""
    model = Model(
        starttime=datetime(2020, 1, 1),
        endtime=datetime(2021, 1, 1),
        crs="EPSG:28992",
        experimental=Experimental(concentration=True),
    )

    model.basin.add(
        Node(1, Point(0, 0), subnetwork_id=1),
        [
            basin.Profile(area=[0.01, 100.0, 100.0], level=[0.0, 1.0, 12.0]),
            basin.State(level=[10.5]),
        ],
    )

    level_min = 1.0
    level = np.linspace(1, 12, 100)
    flow_rate = np.square(level - level_min) / (60 * 60 * 24)
    model.tabulated_rating_curve.add(
        Node(2, Point(1, 0), subnetwork_id=1),
        [tabulated_rating_curve.Static(level=level, flow_rate=flow_rate)],
    )

    model.terminal.add(Node(3, Point(2, 0), subnetwork_id=1))

    model.link.add(
        model.basin[1],
        model.tabulated_rating_curve[2],
    )
    model.link.add(
        model.tabulated_rating_curve[2],
        model.terminal[3],
    )

    return model


def rating_curve_between_basins_model() -> Model:
    """Set up a minimal model which uses a tabulated_rating_curve node."""
    model = Model(
        starttime=datetime(2020, 1, 1),
        endtime=datetime(2021, 1, 1),
        crs="EPSG:28992",
        experimental=Experimental(concentration=True),
    )

    model.basin.add(
        Node(1, Point(0, 0), subnetwork_id=1),
        [
            basin.Profile(area=[0.01, 50.0, 100.0], level=[0.0, 1.0, 12.0]),
            basin.State(level=[10.5]),
        ],
    )

    level_min = 1.0
    level = np.linspace(1, 12, 100)
    flow_rate = np.square(level - level_min) / (60 * 60 * 24)
    model.tabulated_rating_curve.add(
        Node(2, Point(1, 0), subnetwork_id=1),
        [tabulated_rating_curve.Static(level=level, flow_rate=flow_rate)],
    )

    model.basin.add(
        Node(3, Point(2, 0), subnetwork_id=1),
        [
            basin.Profile(area=[0.01, 50.0, 100.0], level=[0.0, 1.0, 12.0]),
            basin.State(level=[5.5]),
        ],
    )

    model.tabulated_rating_curve.add(
        Node(4, Point(3, 0), subnetwork_id=1),
        [tabulated_rating_curve.Static(level=level, flow_rate=flow_rate)],
    )

    model.terminal.add(Node(5, Point(3, 0), subnetwork_id=1))

    model.link.add(
        model.basin[1],
        model.tabulated_rating_curve[2],
    )
    model.link.add(
        model.tabulated_rating_curve[2],
        model.basin[3],
    )
    model.link.add(
        model.basin[3],
        model.tabulated_rating_curve[4],
    )
    model.link.add(
        model.tabulated_rating_curve[4],
        model.terminal[5],
    )

    return model


def manning_resistance_model() -> Model:
    """Set up a minimal model which uses a manning_resistance node."""
    model = Model(
        starttime=datetime(2020, 1, 1),
        endtime=datetime(2021, 1, 1),
        crs="EPSG:28992",
        experimental=Experimental(concentration=True),
    )

    basin_profile = basin.Profile(area=[0.01, 100.0, 100.0], level=[0.0, 1.0, 10.0])

    model.basin.add(
        Node(1, Point(0, 0), subnetwork_id=1), [basin_profile, basin.State(level=[9.5])]
    )
    model.manning_resistance.add(
        Node(2, Point(1, 0), subnetwork_id=1),
        [
            manning_resistance.Static(
                manning_n=[1e7], profile_width=50.0, profile_slope=0.0, length=2000.0
            )
        ],
    )
    model.basin.add(
        Node(3, Point(2, 0), subnetwork_id=1), [basin_profile, basin.State(level=[4.5])]
    )

    model.link.add(
        model.basin[1],
        model.manning_resistance[2],
    )
    model.link.add(
        model.manning_resistance[2],
        model.basin[3],
    )

    return model


def manning_resistance_deep_basin_model() -> Model:
    """Set up two Basins at equal levels joined by a ManningResistance, one profile far below the sill.

    The Manning flow is then large for a tiny level difference, and the flow through the
    node changes direction every few hours. Taken from the national LHM model, where
    capping such a flow by a critical flow that does not vanish at equal levels made the
    flow jump between plus and minus the critical flow and stalled the solver.
    """
    model = Model(
        starttime=datetime(2020, 1, 1),
        endtime=datetime(2020, 1, 11),
        crs="EPSG:28992",
    )

    model.flow_boundary.add(
        Node(1, Point(0, 0)),
        [
            flow_boundary.Time(
                time=[
                    f"2020-01-{day:02d} {hour:02d}:00"
                    for day in range(1, 11)
                    for hour in (0, 6, 12, 18)
                ],
                flow_rate=[0.0, 0.2] * 20,
            )
        ],
    )
    model.basin.add(
        Node(2, Point(1, 0)),
        [
            basin.Profile(area=[25640.0, 26896.0], level=[0.0, 0.5]),
            basin.State(level=[0.4]),
        ],
    )
    model.manning_resistance.add(
        Node(3, Point(2, 0)),
        [
            manning_resistance.Static(
                manning_n=[0.03], profile_width=3.4, profile_slope=6.8, length=500.0
            )
        ],
    )
    model.basin.add(
        Node(4, Point(3, 0)),
        [
            basin.Profile(area=[10.0, 42862.0], level=[-116.0, 0.5]),
            basin.State(level=[0.4]),
        ],
    )
    model.pump.add(Node(5, Point(1, 1)), [pump.Static(flow_rate=[0.1])])
    model.terminal.add(Node(6, Point(1, 2)))

    model.link.add(model.flow_boundary[1], model.basin[2])
    model.link.add(model.basin[2], model.manning_resistance[3])
    model.link.add(model.manning_resistance[3], model.basin[4])
    model.link.add(model.basin[2], model.pump[5])
    model.link.add(model.pump[5], model.terminal[6])

    return model


def manning_resistance_level_boundary_model() -> Model:
    """Set up a Basin between two LevelBoundary nodes, connected by ManningResistance nodes.

    The upstream LevelBoundary drops below its bottom after 10 days, after which no water
    flows over the sill in either direction, and the Basin drains to the downstream level.
    """
    model = Model(
        starttime=datetime(2020, 1, 1),
        endtime=datetime(2020, 1, 21),
        crs="EPSG:28992",
    )

    model.level_boundary.add(
        Node(1, Point(0, 0)),
        [
            level_boundary.Time(
                time=["2020-01-01", "2020-01-11"], level=[2.0, 0.5], bottom=1.0
            )
        ],
    )
    model.manning_resistance.add(
        Node(2, Point(1, 0)),
        [
            manning_resistance.Static(
                manning_n=[0.04], profile_width=5.0, profile_slope=1.0, length=1000.0
            )
        ],
    )
    model.basin.add(
        Node(3, Point(2, 0)),
        [
            basin.Profile(area=[1000.0, 1000.0], level=[0.0, 3.0]),
            basin.State(level=[1.0]),
        ],
    )
    model.manning_resistance.add(
        Node(4, Point(3, 0)),
        [
            manning_resistance.Static(
                manning_n=[0.04], profile_width=5.0, profile_slope=1.0, length=1000.0
            )
        ],
    )
    model.level_boundary.add(
        Node(5, Point(4, 0)), [level_boundary.Static(level=[0.5], bottom=0.0)]
    )

    model.link.add(model.level_boundary[1], model.manning_resistance[2])
    model.link.add(model.manning_resistance[2], model.basin[3])
    model.link.add(model.basin[3], model.manning_resistance[4])
    model.link.add(model.manning_resistance[4], model.level_boundary[5])

    return model


def misc_nodes_model() -> Model:
    """Set up a minimal model using flow_boundary and pump nodes."""
    model = Model(
        starttime=datetime(2020, 1, 1),
        endtime=datetime(2021, 1, 1),
        crs="EPSG:28992",
        solver=Solver(dt=24 * 60 * 60, algorithm="Euler"),
        experimental=Experimental(concentration=True),
    )

    basin_shared = [
        basin.Profile(area=[0.01, 100.0, 100.0], level=[0.0, 1.0, 2.0]),
        basin.State(level=[10.5]),
    ]

    model.flow_boundary.add(
        Node(1, Point(0, 0)), [flow_boundary.Static(flow_rate=[1.5e-4])]
    )
    model.basin.add(Node(3, Point(0, 2)), basin_shared)
    model.pump.add(Node(4, Point(0, 3)), [pump.Static(flow_rate=[1e-4])])
    model.basin.add(Node(5, Point(0, 4)), basin_shared)

    model.link.add(
        model.flow_boundary[1],
        model.basin[3],
    )
    model.link.add(
        model.basin[3],
        model.pump[4],
    )
    model.link.add(
        model.pump[4],
        model.basin[5],
    )

    return model


def pid_control_equation_model() -> Model:
    """Set up a model with pid control for an analytical solution test."""
    model = Model(
        starttime=datetime(2020, 1, 1),
        endtime=datetime(2020, 1, 1, 0, 5, 0),
        crs="EPSG:28992",
        experimental=Experimental(concentration=True),
    )
    model.basin.add(
        Node(1, Point(0, 0)),
        [
            basin.Profile(area=[0.01, 100.0, 100.0], level=[0.0, 1.0, 2.0]),
            basin.State(level=[10.5]),
        ],
    )
    # Pump flow_rate will be overwritten by the PidControl
    model.pump.add(Node(2, Point(1, 0)), [pump.Static(flow_rate=[0.0])])
    model.terminal.add(Node(3, Point(2, 0)))
    model.pid_control.add(
        Node(4, Point(0.5, 1)),
        [
            pid_control.Static(
                listen_node_id=[1],
                target=10.0,
                proportional=-2.5,
                integral=-0.001,
                derivative=10.0,
            )
        ],
    )

    model.link.add(
        model.basin[1],
        model.pump[2],
    )
    model.link.add(
        model.pump[2],
        model.terminal[3],
    )
    model.link.add(
        model.pid_control[4],
        model.pump[2],
    )

    return model


def junction_equation_model() -> Model:
    """Set up a minimal model with a Junction that divides the flow for an equation test.

    The inflow of Junction #4 comes from a TabulatedRatingCurve, a FlowBoundary and a
    PID controlled Pump, so the Junction flows depend on the Basin storages and on the PID
    integral. UserDemand #5 takes precedence over the division of the remainder over
    Basin #9 and Terminal #6, so that the Junction flows change the storage of a Basin.
    """
    model = Model(
        starttime=datetime(2020, 1, 1),
        endtime=datetime(2021, 1, 1),
        crs="EPSG:28992",
    )

    b1 = model.basin.add(
        Node(1, Point(0, 0)),
        [
            basin.Profile(area=[100000.0, 100000.0], level=[0.0, 3.0]),
            basin.State(level=[5.0]),
        ],
    )

    trc = model.tabulated_rating_curve.add(
        Node(2, Point(1, 0)),
        [tabulated_rating_curve.Static(level=[0.0, 3.0], flow_rate=[0.0, 1e-1])],
    )

    fb = model.flow_boundary.add(
        Node(3, Point(1, 2)), [flow_boundary.Static(flow_rate=[5e-2])]
    )

    jct = model.junction.add(
        Node(4, Point(2, 1)),
        [junction.Static(to_node_id=[9, 6], fraction=[1 / 3, np.nan])],
    )

    ud = model.user_demand.add(
        Node(5, Point(3, 0)),
        tables=[user_demand.Static(demand=[3e-2], return_factor=[1.0])],
    )

    t = model.terminal.add(Node(6, Point(4, 1)))

    b2 = model.basin.add(
        Node(9, Point(4, 2)),
        [
            basin.Profile(area=[100000.0, 100000.0], level=[0.0, 100.0]),
            basin.State(level=[1.0]),
        ],
    )

    # PID controlled Pump from a Basin which is not fed by the Junction, into Junction #4
    b3 = model.basin.add(
        Node(10, Point(0, 3)),
        [
            basin.Profile(area=1000.0, level=[0.0, 10.0]),
            basin.State(level=[6.0]),
        ],
    )

    fb2 = model.flow_boundary.add(
        Node(11, Point(-1, 3)), [flow_boundary.Static(flow_rate=[1e-3])]
    )

    # The flow rate is overwritten by the PID controller
    pmp = model.pump.add(Node(12, Point(1, 3)), [pump.Static(flow_rate=[0.0])])

    pid = model.pid_control.add(
        Node(13, Point(1, 4)),
        [
            pid_control.Static(
                listen_node_id=[10],
                target=[5.5],
                proportional=[-5e-3],
                integral=[-7e-10],
                derivative=[-8e3],
            )
        ],
    )

    model.link.add(b1, trc)
    model.link.add(trc, jct)
    model.link.add(fb, jct)
    model.link.add(jct, ud)
    model.link.add(ud, t)
    model.link.add(jct, b2)
    model.link.add(jct, t)
    model.link.add(fb2, b3)
    model.link.add(b3, pmp)
    model.link.add(pmp, jct)
    model.link.add(pid, pmp)

    return model
