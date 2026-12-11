\ File written by HiGHS .lp file handler
min
 obj: +1000 flow_(LevelBoundary_#5,_Outlet_#4)_ +40 flow_(Outlet_#4,_Basin_#1)_ +40 flow_(Outlet_#3,_Terminal_#6)_ 
st
 volume_conservation_Basin_#1_: +1 basin_storage_change_Basin_#1_ -1 flow_(Outlet_#4,_Basin_#1)_ +1 flow_(Basin_#1,_Outlet_#3)_ = +0.00024683175444811388
 flow_conservation_outlet_Outlet_#3_: +1 flow_(Basin_#1,_Outlet_#3)_ -1 flow_(Outlet_#3,_Terminal_#6)_ = +0
 flow_conservation_outlet_Outlet_#4_: +1 flow_(LevelBoundary_#5,_Outlet_#4)_ -1 flow_(Outlet_#4,_Basin_#1)_ = +0
 outlet_constraint_Outlet_#3_: -0.00012341587722405697 low_storage_factor_Basin_#1_ +1 flow_(Basin_#1,_Outlet_#3)_ = +0
 outlet_constraint_Outlet_#4_: +1 flow_(LevelBoundary_#5,_Outlet_#4)_ = +0
 storage_constraint_lower_(Basin_#1,_priority_1)_: +1 basin_storage_change_Basin_#1_ +1 level_demand_error_lower_first_(Basin_#1,_priority_1)_ -1 storage_slack_lower_(Basin_#1,_priority_1)_ = -0.026869617220324004
 storage_constraint_upper_(Basin_#1,_priority_1)_: -1 basin_storage_change_Basin_#1_ +1 level_demand_error_upper_first_(Basin_#1,_priority_1)_ -1 storage_slack_upper_(Basin_#1,_priority_1)_ = +0.026869617220324004
 average_storage_unit_error_constraint_(priority_1,_lower)_: -1 level_demand_error_lower_first_(Basin_#1,_priority_1)_ +1 average_storage_unit_error_lower_priority_1_ = +0
 average_storage_unit_error_constraint_(priority_1,_upper)_: -1 level_demand_error_upper_first_(Basin_#1,_priority_1)_ +1 average_storage_unit_error_upper_priority_1_ = +0
 level_demand_fairness_error_constraint_(Basin_#1,_priority_1,_lower)_: -1 level_demand_error_lower_first_(Basin_#1,_priority_1)_ +1 level_demand_error_lower_second_(Basin_#1,_priority_1)_ -1 level_demand_fairness_error_slack_lower_(Basin_#1,_priority_1)_ +1 average_storage_unit_error_lower_priority_1_ = +0
 level_demand_fairness_error_constraint_(Basin_#1,_priority_1,_upper)_: -1 level_demand_error_upper_first_(Basin_#1,_priority_1)_ +1 level_demand_error_upper_second_(Basin_#1,_priority_1)_ -1 level_demand_fairness_error_slack_upper_(Basin_#1,_priority_1)_ +1 average_storage_unit_error_upper_priority_1_ = +0
bounds
 -0.85726039607354676 <= basin_storage_change_Basin_#1_
 low_storage_factor_Basin_#1_ <= 1
 flow_(LevelBoundary_#5,_Outlet_#4)_ free
 flow_(Outlet_#4,_Basin_#1)_ free
 flow_(Basin_#1,_Outlet_#3)_ free
 flow_(Outlet_#3,_Terminal_#6)_ free
 flow_change_Outlet_#3_ = 0
 flow_change_Outlet_#4_ = 0
 flow_change_slack_negative_Outlet_#3_ = 0
 flow_change_slack_negative_Outlet_#4_ = 0
 flow_change_slack_positive_Outlet_#3_ = 0
 flow_change_slack_positive_Outlet_#4_ = 0
end
