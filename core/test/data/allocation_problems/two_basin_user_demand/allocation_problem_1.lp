\ File written by HiGHS .lp file handler
min
 obj: +1 flow_change_Outlet_#7_ +1.01 flow_change_Outlet_#9_ 
st
 volume_conservation_Basin_#3_: +1 basin_storage_change_Basin_#3_ -1 flow_(FlowBoundary_#1,_Basin_#3)_ +1 flow_(Basin_#3,_UserDemand_#5)_ +1 flow_(Basin_#3,_Outlet_#7)_ = +0
 volume_conservation_Basin_#4_: +1 basin_storage_change_Basin_#4_ -1 flow_(FlowBoundary_#2,_Basin_#4)_ +1 flow_(Basin_#4,_UserDemand_#5)_ +1 flow_(Basin_#4,_Outlet_#9)_ = +0
 flow_conservation_outlet_Outlet_#7_: +1 flow_(Basin_#3,_Outlet_#7)_ -1 flow_(Outlet_#7,_Terminal_#8)_ = +0
 flow_conservation_outlet_Outlet_#9_: +1 flow_(Basin_#4,_Outlet_#9)_ -1 flow_(Outlet_#9,_Terminal_#10)_ = +0
 user_demand_allocated_sum_constraint_UserDemand_#5_: +1 flow_(Basin_#3,_UserDemand_#5)_ +1 flow_(Basin_#4,_UserDemand_#5)_ -1 user_demand_allocated_(UserDemand_#5,_priority_2)_ = +0
 user_demand_relative_error_constraint_(UserDemand_#5,_priority_2)_: +1 user_demand_allocated_(UserDemand_#5,_priority_2)_ +0.17280000000000001 user_demand_error_first_(UserDemand_#5,_priority_2)_ -1 user_demand_relative_error_slack_(UserDemand_#5,_priority_2)_ = +0.17280000000000001
 user_demand_return_flow_UserDemand_#5_: -1 flow_(Basin_#3,_UserDemand_#5)_ -1 flow_(Basin_#4,_UserDemand_#5)_ +1 flow_(UserDemand_#5,_Terminal_#6)_ = +0
 storage_constraint_lower_(Basin_#3,_priority_1)_: +1 basin_storage_change_Basin_#3_ +1 level_demand_error_lower_first_(Basin_#3,_priority_1)_ -1 storage_slack_lower_(Basin_#3,_priority_1)_ = +0
 storage_constraint_lower_(Basin_#4,_priority_1)_: +1 basin_storage_change_Basin_#4_ +1 level_demand_error_lower_first_(Basin_#4,_priority_1)_ -1 storage_slack_lower_(Basin_#4,_priority_1)_ = +0
 storage_constraint_upper_(Basin_#3,_priority_1)_: -1 basin_storage_change_Basin_#3_ +1 level_demand_error_upper_first_(Basin_#3,_priority_1)_ -1 storage_slack_upper_(Basin_#3,_priority_1)_ = +0
 storage_constraint_upper_(Basin_#4,_priority_1)_: -1 basin_storage_change_Basin_#4_ +1 level_demand_error_upper_first_(Basin_#4,_priority_1)_ -1 storage_slack_upper_(Basin_#4,_priority_1)_ = +0
 average_flow_unit_error_constraint_priority_2_: -1 user_demand_error_first_(UserDemand_#5,_priority_2)_ +1 average_flow_unit_error_priority_2_ = +0
 user_demand_fairness_error_constraint_(UserDemand_#5,_priority_2)_: -1 user_demand_error_first_(UserDemand_#5,_priority_2)_ +1 user_demand_error_second_(UserDemand_#5,_priority_2)_ -1 user_demand_fairness_error_slack_(UserDemand_#5,_priority_2)_ +1 average_flow_unit_error_priority_2_ = +0
 average_storage_unit_error_constraint_(priority_1,_lower)_: -1 level_demand_error_lower_first_(Basin_#3,_priority_1)_ -1 level_demand_error_lower_first_(Basin_#4,_priority_1)_ +2 average_storage_unit_error_lower_priority_1_ = +0
 average_storage_unit_error_constraint_(priority_1,_upper)_: -1 level_demand_error_upper_first_(Basin_#3,_priority_1)_ -1 level_demand_error_upper_first_(Basin_#4,_priority_1)_ +2 average_storage_unit_error_upper_priority_1_ = +0
 level_demand_fairness_error_constraint_(Basin_#3,_priority_1,_lower)_: -1 level_demand_error_lower_first_(Basin_#3,_priority_1)_ +1 level_demand_error_lower_second_(Basin_#3,_priority_1)_ -1 level_demand_fairness_error_slack_lower_(Basin_#3,_priority_1)_ +1 average_storage_unit_error_lower_priority_1_ = +0
 level_demand_fairness_error_constraint_(Basin_#4,_priority_1,_lower)_: -1 level_demand_error_lower_first_(Basin_#4,_priority_1)_ +1 level_demand_error_lower_second_(Basin_#4,_priority_1)_ -1 level_demand_fairness_error_slack_lower_(Basin_#4,_priority_1)_ +1 average_storage_unit_error_lower_priority_1_ = +0
 level_demand_fairness_error_constraint_(Basin_#3,_priority_1,_upper)_: -1 level_demand_error_upper_first_(Basin_#3,_priority_1)_ +1 level_demand_error_upper_second_(Basin_#3,_priority_1)_ -1 level_demand_fairness_error_slack_upper_(Basin_#3,_priority_1)_ +1 average_storage_unit_error_upper_priority_1_ = +0
 level_demand_fairness_error_constraint_(Basin_#4,_priority_1,_upper)_: -1 level_demand_error_upper_first_(Basin_#4,_priority_1)_ +1 level_demand_error_upper_second_(Basin_#4,_priority_1)_ -1 level_demand_fairness_error_slack_upper_(Basin_#4,_priority_1)_ +1 average_storage_unit_error_upper_priority_1_ = +0
 flow_change_constraint_(Outlet_#7,_sign_minus_1)_: +1 flow_(Basin_#3,_Outlet_#7)_ +1 flow_change_Outlet_#7_ -1 flow_change_slack_negative_Outlet_#7_ = +0
 flow_change_constraint_(Outlet_#7,_sign_1)_: -1 flow_(Basin_#3,_Outlet_#7)_ +1 flow_change_Outlet_#7_ -1 flow_change_slack_positive_Outlet_#7_ = -0
 flow_change_constraint_(Outlet_#9,_sign_minus_1)_: +1 flow_(Basin_#4,_Outlet_#9)_ +1 flow_change_Outlet_#9_ -1 flow_change_slack_negative_Outlet_#9_ = +0
 flow_change_constraint_(Outlet_#9,_sign_1)_: -1 flow_(Basin_#4,_Outlet_#9)_ +1 flow_change_Outlet_#9_ -1 flow_change_slack_positive_Outlet_#9_ = -0
bounds
 -1 <= basin_storage_change_Basin_#3_
 -1 <= basin_storage_change_Basin_#4_
 low_storage_factor_Basin_#3_ <= 1
 low_storage_factor_Basin_#4_ <= 1
 flow_(FlowBoundary_#1,_Basin_#3)_ = 0.086400000000000005
 flow_(FlowBoundary_#2,_Basin_#4)_ = 0.17280000000000001
 flow_(Basin_#3,_UserDemand_#5)_ <= 0.17280000000000001
 flow_(Basin_#4,_UserDemand_#5)_ <= 0.17280000000000001
 flow_(UserDemand_#5,_Terminal_#6)_ <= 0.17280000000000001
 flow_(Basin_#3,_Outlet_#7)_ <= 86.400000000000006
 flow_(Outlet_#7,_Terminal_#8)_ <= 86.400000000000006
 flow_(Basin_#4,_Outlet_#9)_ <= 86.400000000000006
 flow_(Outlet_#9,_Terminal_#10)_ <= 86.400000000000006
 user_demand_allocated_(UserDemand_#5,_priority_2)_ <= 0.17280000000000001
 user_demand_error_first_(UserDemand_#5,_priority_2)_ <= 1
 user_demand_error_second_(UserDemand_#5,_priority_2)_ <= 1
 average_flow_unit_error_priority_2_ <= 1
end
