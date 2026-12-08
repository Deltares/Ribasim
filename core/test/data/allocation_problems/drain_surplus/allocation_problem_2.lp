\ File written by HiGHS .lp file handler
min
 obj: +1 flow_change_Outlet_#2_ 
st
 volume_conservation_Basin_#1_: +1 basin_storage_change_Basin_#1_ +1 flow_(Basin_#1,_Outlet_#2)_ = +0
 flow_conservation_outlet_Outlet_#2_: +1 flow_(Basin_#1,_Outlet_#2)_ -1 flow_(Outlet_#2,_Terminal_#3)_ = +0
 storage_constraint_lower_(Basin_#1,_priority_1)_: +1 basin_storage_change_Basin_#1_ +1 level_demand_error_lower_first_(Basin_#1,_priority_1)_ -1 storage_slack_lower_(Basin_#1,_priority_1)_ = -1.2238033635187582
 storage_constraint_upper_(Basin_#1,_priority_1)_: -1 basin_storage_change_Basin_#1_ +1 level_demand_error_upper_first_(Basin_#1,_priority_1)_ -1 storage_slack_upper_(Basin_#1,_priority_1)_ = +0.57697283311772318
 average_storage_unit_error_constraint_(priority_1,_lower)_: -1 level_demand_error_lower_first_(Basin_#1,_priority_1)_ +1 average_storage_unit_error_lower_priority_1_ = +0
 average_storage_unit_error_constraint_(priority_1,_upper)_: -1 level_demand_error_upper_first_(Basin_#1,_priority_1)_ +1 average_storage_unit_error_upper_priority_1_ = +0
 level_demand_fairness_error_constraint_(Basin_#1,_priority_1,_lower)_: -1 level_demand_error_lower_first_(Basin_#1,_priority_1)_ +1 level_demand_error_lower_second_(Basin_#1,_priority_1)_ -1 level_demand_fairness_error_slack_lower_(Basin_#1,_priority_1)_ +1 average_storage_unit_error_lower_priority_1_ = +0
 level_demand_fairness_error_constraint_(Basin_#1,_priority_1,_upper)_: -1 level_demand_error_upper_first_(Basin_#1,_priority_1)_ +1 level_demand_error_upper_second_(Basin_#1,_priority_1)_ -1 level_demand_fairness_error_slack_upper_(Basin_#1,_priority_1)_ +1 average_storage_unit_error_upper_priority_1_ = +0
 flow_change_constraint_(Outlet_#2,_sign_minus_1)_: +1 flow_(Basin_#1,_Outlet_#2)_ +1 flow_change_Outlet_#2_ -1 flow_change_slack_negative_Outlet_#2_ = +0.041914618369987063
 flow_change_constraint_(Outlet_#2,_sign_1)_: -1 flow_(Basin_#1,_Outlet_#2)_ +1 flow_change_Outlet_#2_ -1 flow_change_slack_positive_Outlet_#2_ = -0.041914618369987063
bounds
 -1.2238033635187582 <= basin_storage_change_Basin_#1_
 low_storage_factor_Basin_#1_ <= 1
 flow_(Basin_#1,_Outlet_#2)_ <= 0.041914618369987063
 flow_(Outlet_#2,_Terminal_#3)_ <= 0.041914618369987063
end
