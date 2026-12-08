# Automatically generated file. Do not modify.

# Table for connectivity
# "Basin": ["LinearResistance"] means that the downstream of basin can be LinearResistance only
node_type_connectivity: dict[str, list[str]] = {
    "Basin": [
        "LinearResistance",
        "TabulatedRatingCurve",
        "ManningResistance",
        "Pump",
        "Outlet",
        "UserDemand",
        "Junction",
    ],
    "ContinuousControl": [
        "Pump",
        "Outlet",
    ],
    "DiscreteControl": [
        "Pump",
        "Outlet",
        "TabulatedRatingCurve",
        "LinearResistance",
        "ManningResistance",
        "PidControl",
    ],
    "FlowBoundary": [
        "Basin",
        "Terminal",
        "LevelBoundary",
        "Junction",
    ],
    "FlowDemand": [
        "LinearResistance",
        "ManningResistance",
        "TabulatedRatingCurve",
        "Pump",
        "Outlet",
    ],
    "Junction": [
        "Basin",
        "Junction",
        "LinearResistance",
        "TabulatedRatingCurve",
        "ManningResistance",
        "Pump",
        "Outlet",
        "UserDemand",
        "Terminal",
        "LevelBoundary",
    ],
    "LevelBoundary": [
        "LinearResistance",
        "Pump",
        "Outlet",
        "TabulatedRatingCurve",
    ],
    "LevelDemand": [
        "Basin",
    ],
    "LinearResistance": [
        "Basin",
        "LevelBoundary",
        "Junction",
    ],
    "ManningResistance": [
        "Basin",
        "Junction",
    ],
    "Observation": [],
    "Outlet": [
        "Basin",
        "Terminal",
        "LevelBoundary",
        "Junction",
    ],
    "PidControl": [
        "Pump",
        "Outlet",
    ],
    "Pump": [
        "Basin",
        "Terminal",
        "LevelBoundary",
        "Junction",
    ],
    "TabulatedRatingCurve": [
        "Basin",
        "Terminal",
        "LevelBoundary",
        "Junction",
    ],
    "Terminal": [],
    "UserDemand": [
        "Basin",
        "Terminal",
        "LevelBoundary",
        "Junction",
    ],
}


# Function to validate connection
def can_connect(node_type_up: str, node_type_down: str) -> bool:
    if node_type_up in node_type_connectivity:
        return node_type_down in node_type_connectivity[node_type_up]
    return False


# Neighbor amount bounds per link type and node type: [in_min, in_max, out_min, out_max]
link_neighbor_amount: dict[str, dict[str, list[int]]] = {
    "flow": {
        "Basin": [0, 9223372036854775807, 0, 9223372036854775807],
        "ContinuousControl": [0, 0, 0, 0],
        "DiscreteControl": [0, 0, 0, 0],
        "FlowBoundary": [0, 0, 1, 1],
        "FlowDemand": [0, 0, 0, 0],
        "Junction": [0, 9223372036854775807, 0, 9223372036854775807],
        "LevelBoundary": [0, 9223372036854775807, 0, 9223372036854775807],
        "LevelDemand": [0, 0, 0, 0],
        "LinearResistance": [1, 1, 1, 1],
        "ManningResistance": [1, 1, 1, 1],
        "Observation": [0, 0, 0, 0],
        "Outlet": [1, 1, 1, 1],
        "PidControl": [0, 0, 0, 0],
        "Pump": [1, 1, 1, 1],
        "TabulatedRatingCurve": [1, 1, 1, 1],
        "Terminal": [1, 9223372036854775807, 0, 0],
        "UserDemand": [1, 9223372036854775807, 1, 1],
    },
    "control": {
        "Basin": [0, 1, 0, 0],
        "ContinuousControl": [0, 0, 1, 9223372036854775807],
        "DiscreteControl": [0, 0, 1, 9223372036854775807],
        "FlowBoundary": [0, 0, 0, 0],
        "FlowDemand": [0, 0, 1, 1],
        "Junction": [0, 0, 0, 0],
        "LevelBoundary": [0, 0, 0, 0],
        "LevelDemand": [0, 0, 1, 9223372036854775807],
        "LinearResistance": [0, 1, 0, 0],
        "ManningResistance": [0, 1, 0, 0],
        "Observation": [0, 0, 0, 0],
        "Outlet": [0, 2, 0, 0],
        "PidControl": [0, 1, 1, 1],
        "Pump": [0, 2, 0, 0],
        "TabulatedRatingCurve": [0, 1, 0, 0],
        "Terminal": [0, 0, 0, 0],
        "UserDemand": [0, 0, 0, 0],
    },
    "listen": {
        "Basin": [0, 0, 0, 9223372036854775807],
        "ContinuousControl": [1, 9223372036854775807, 0, 0],
        "DiscreteControl": [1, 9223372036854775807, 0, 0],
        "FlowBoundary": [0, 0, 0, 9223372036854775807],
        "FlowDemand": [0, 0, 0, 9223372036854775807],
        "Junction": [0, 0, 0, 9223372036854775807],
        "LevelBoundary": [0, 0, 0, 9223372036854775807],
        "LevelDemand": [0, 0, 0, 9223372036854775807],
        "LinearResistance": [0, 0, 0, 9223372036854775807],
        "ManningResistance": [0, 0, 0, 9223372036854775807],
        "Observation": [0, 0, 0, 0],
        "Outlet": [0, 0, 0, 9223372036854775807],
        "PidControl": [1, 9223372036854775807, 0, 0],
        "Pump": [0, 0, 0, 9223372036854775807],
        "TabulatedRatingCurve": [0, 0, 0, 9223372036854775807],
        "Terminal": [0, 0, 0, 9223372036854775807],
        "UserDemand": [0, 0, 0, 9223372036854775807],
    },
    "observation": {
        "Basin": [0, 9223372036854775807, 0, 0],
        "ContinuousControl": [0, 9223372036854775807, 0, 0],
        "DiscreteControl": [0, 9223372036854775807, 0, 0],
        "FlowBoundary": [0, 9223372036854775807, 0, 0],
        "FlowDemand": [0, 9223372036854775807, 0, 0],
        "Junction": [0, 9223372036854775807, 0, 0],
        "LevelBoundary": [0, 9223372036854775807, 0, 0],
        "LevelDemand": [0, 9223372036854775807, 0, 0],
        "LinearResistance": [0, 9223372036854775807, 0, 0],
        "ManningResistance": [0, 9223372036854775807, 0, 0],
        "Observation": [0, 0, 0, 1],
        "Outlet": [0, 9223372036854775807, 0, 0],
        "PidControl": [0, 9223372036854775807, 0, 0],
        "Pump": [0, 9223372036854775807, 0, 0],
        "TabulatedRatingCurve": [0, 9223372036854775807, 0, 0],
        "Terminal": [0, 9223372036854775807, 0, 0],
        "UserDemand": [0, 9223372036854775807, 0, 0],
    },
}

# Rules checked per table on its rows, from the checks that core and the schemas share
row_checks: dict[str, list[str]] = {
    "Basin / concentration": [
        r"`drainage` is at least 0",
        r"`precipitation` is at least 0",
        r"`surface_runoff` is at least 0",
    ],
    "Basin / concentration_external, Basin / concentration_state, FlowBoundary / concentration, LevelBoundary / concentration": [
        r"`concentration` is at least 0",
    ],
    "Basin / static, Basin / time": [
        r"`precipitation` is at least 0",
        r"`surface_runoff` is at least 0",
        r"`potential_evaporation` is at least 0",
        r"`drainage` is at least 0",
        r"`infiltration` is at least 0",
    ],
    "ContinuousControl / variable, DiscreteControl / variable": [
        r"`variable` is one of `level`, `storage`, `flow_rate`, `one`, `concentration.<substance>`, `concentration_external.<substance>` or `compound_variable.<id>`",
    ],
    "DiscreteControl / condition": [
        r"`threshold_low` is at most `threshold_high`",
    ],
    "FlowBoundary / static": [
        r"`flow_rate` is at least 0",
    ],
    "FlowBoundary / time": [
        r"`flow_rate` is at least 0",
        r"`interpolation` is one of `block`, `linear`",
    ],
    "Junction / static": [
        r"`fraction` is between 0 and 1",
    ],
    "LevelDemand / static, LevelDemand / time": [
        r"`min_level` is at most `max_level`",
    ],
    "ManningResistance / static": [
        r"`profile_width` and `profile_slope` are not all 0",
    ],
    "Outlet / static, Pump / static": [
        r"`flow_rate` is at least 0",
        r"`min_flow_rate` is at most `max_flow_rate`, unless a control state leaves one of them empty",
        r"`max_flow_rate` is finite if `allocation_controlled` is true",
    ],
    "Outlet / time, Pump / time": [
        r"`flow_rate` is at least 0",
        r"`min_flow_rate` is at most `max_flow_rate`",
    ],
    "UserDemand / static, UserDemand / time": [
        r"`return_factor` is between 0 and 1",
        r"`demand` is at least 0",
    ],
}
