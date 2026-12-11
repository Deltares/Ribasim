\ File written by HiGHS .lp file handler
min
 obj: +1 flow_change_Outlet_#3_ 
st
 volume_conservation_Basin_#4_: +1 basin_storage_change_Basin_#4_ -32400 flow_(Outlet_#3,_Basin_#4)_ = +0
 flow_conservation_outlet_Outlet_#3_: +1 flow_(LevelBoundary_#1,_Outlet_#3)_ -1 flow_(Outlet_#3,_Basin_#4)_ = +0
 storage_constraint_lower_(Basin_#4,_priority_1)_: +1 basin_storage_change_Basin_#4_ +1 level_demand_error_lower_first_(Basin_#4,_priority_1)_ >= +878.39999999999998
 storage_constraint_upper_(Basin_#4,_priority_1)_: -1 basin_storage_change_Basin_#4_ +1 level_demand_error_upper_first_(Basin_#4,_priority_1)_ >= -878.39999999999998
 average_storage_unit_error_constraint_(priority_1,_lower)_: -1 level_demand_error_lower_first_(Basin_#4,_priority_1)_ +1 average_storage_unit_error_lower_priority_1_ = +0
 average_storage_unit_error_constraint_(priority_1,_upper)_: -1 level_demand_error_upper_first_(Basin_#4,_priority_1)_ +1 average_storage_unit_error_upper_priority_1_ = +0
 level_demand_fairness_error_constraint_(Basin_#4,_priority_1,_lower)_: -1 level_demand_error_lower_first_(Basin_#4,_priority_1)_ +1 level_demand_error_lower_second_(Basin_#4,_priority_1)_ +1 average_storage_unit_error_lower_priority_1_ >= +0
 level_demand_fairness_error_constraint_(Basin_#4,_priority_1,_upper)_: -1 level_demand_error_upper_first_(Basin_#4,_priority_1)_ +1 level_demand_error_upper_second_(Basin_#4,_priority_1)_ +1 average_storage_unit_error_upper_priority_1_ >= +0
 flow_change_constraint_(Outlet_#3,_sign_minus_1)_: +1 flow_(LevelBoundary_#1,_Outlet_#3)_ +1 flow_change_Outlet_#3_ >= +0.00040000000000000002
 flow_change_constraint_(Outlet_#3,_sign_1)_: -1 flow_(LevelBoundary_#1,_Outlet_#3)_ +1 flow_change_Outlet_#3_ >= -0.00040000000000000002
bounds
 -121.59999999999999 <= basin_storage_change_Basin_#4_
 low_storage_factor_Basin_#4_ <= 1
 flow_(LevelBoundary_#1,_Outlet_#3)_ <= 0.00040000000000000002
 flow_(Outlet_#3,_Basin_#4)_ <= 0.00040000000000000002
end
