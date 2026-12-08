\ File written by HiGHS .lp file handler
min
 obj: +1 user_demand_error_second_(UserDemand_#3,_priority_2)_ 
st
 volume_conservation_Basin_#2_: +1 basin_storage_change_Basin_#2_ -1 flow_(FlowBoundary_#1,_Basin_#2)_ +1 flow_(Basin_#2,_UserDemand_#3)_ = +0.011667266834713719
 volume_conservation_Basin_#5_: +1 basin_storage_change_Basin_#5_ -1 flow_(UserDemand_#3,_Basin_#5)_ = +0
 user_demand_allocated_sum_constraint_UserDemand_#3_: +1 flow_(Basin_#2,_UserDemand_#3)_ -1 user_demand_allocated_(UserDemand_#3,_priority_2)_ = +0
 user_demand_relative_error_constraint_(UserDemand_#3,_priority_2)_: +1 user_demand_allocated_(UserDemand_#3,_priority_2)_ +0.017500900252070583 user_demand_error_first_(UserDemand_#3,_priority_2)_ -1 user_demand_relative_error_slack_(UserDemand_#3,_priority_2)_ = +0.017500900252070583
 user_demand_return_flow_UserDemand_#3_: -0.20000000000000001 flow_(Basin_#2,_UserDemand_#3)_ +1 flow_(UserDemand_#3,_Basin_#5)_ = +0
 storage_constraint_lower_(Basin_#2,_priority_1)_: +1 basin_storage_change_Basin_#2_ +1 level_demand_error_lower_first_(Basin_#2,_priority_1)_ -1 storage_slack_lower_(Basin_#2,_priority_1)_ = +0.14115952466690673
 storage_constraint_lower_(Basin_#5,_priority_1)_: +1 basin_storage_change_Basin_#5_ +1 level_demand_error_lower_first_(Basin_#5,_priority_1)_ -1 storage_slack_lower_(Basin_#5,_priority_1)_ = +0.18005041411595246
 storage_constraint_upper_(Basin_#2,_priority_1)_: -1 basin_storage_change_Basin_#2_ +1 level_demand_error_upper_first_(Basin_#2,_priority_1)_ -1 storage_slack_upper_(Basin_#2,_priority_1)_ = -0.32120993878285919
 storage_constraint_upper_(Basin_#5,_priority_1)_: -1 basin_storage_change_Basin_#5_ +1 level_demand_error_upper_first_(Basin_#5,_priority_1)_ -1 storage_slack_upper_(Basin_#5,_priority_1)_ = -0.36010082823190492
 average_flow_unit_error_constraint_priority_2_: -1 user_demand_error_first_(UserDemand_#3,_priority_2)_ +1 average_flow_unit_error_priority_2_ = +0
 user_demand_fairness_error_constraint_(UserDemand_#3,_priority_2)_: -1 user_demand_error_first_(UserDemand_#3,_priority_2)_ +1 user_demand_error_second_(UserDemand_#3,_priority_2)_ -1 user_demand_fairness_error_slack_(UserDemand_#3,_priority_2)_ +1 average_flow_unit_error_priority_2_ = +0
 average_storage_unit_error_constraint_(priority_1,_lower)_: -1 level_demand_error_lower_first_(Basin_#2,_priority_1)_ -1 level_demand_error_lower_first_(Basin_#5,_priority_1)_ +2 average_storage_unit_error_lower_priority_1_ = +0
 average_storage_unit_error_constraint_(priority_1,_upper)_: -1 level_demand_error_upper_first_(Basin_#2,_priority_1)_ -1 level_demand_error_upper_first_(Basin_#5,_priority_1)_ +2 average_storage_unit_error_upper_priority_1_ = +0
 level_demand_fairness_error_constraint_(Basin_#2,_priority_1,_lower)_: -1 level_demand_error_lower_first_(Basin_#2,_priority_1)_ +1 level_demand_error_lower_second_(Basin_#2,_priority_1)_ -1 level_demand_fairness_error_slack_lower_(Basin_#2,_priority_1)_ +1 average_storage_unit_error_lower_priority_1_ = +0
 level_demand_fairness_error_constraint_(Basin_#5,_priority_1,_lower)_: -1 level_demand_error_lower_first_(Basin_#5,_priority_1)_ +1 level_demand_error_lower_second_(Basin_#5,_priority_1)_ -1 level_demand_fairness_error_slack_lower_(Basin_#5,_priority_1)_ +1 average_storage_unit_error_lower_priority_1_ = +0
 level_demand_fairness_error_constraint_(Basin_#2,_priority_1,_upper)_: -1 level_demand_error_upper_first_(Basin_#2,_priority_1)_ +1 level_demand_error_upper_second_(Basin_#2,_priority_1)_ -1 level_demand_fairness_error_slack_upper_(Basin_#2,_priority_1)_ +1 average_storage_unit_error_upper_priority_1_ = +0
 level_demand_fairness_error_constraint_(Basin_#5,_priority_1,_upper)_: -1 level_demand_error_upper_first_(Basin_#5,_priority_1)_ +1 level_demand_error_upper_second_(Basin_#5,_priority_1)_ -1 level_demand_fairness_error_slack_upper_(Basin_#5,_priority_1)_ +1 average_storage_unit_error_upper_priority_1_ = +0
bounds
 -0.21894130356499819 <= basin_storage_change_Basin_#2_
 -0.18005041411595246 <= basin_storage_change_Basin_#5_
 low_storage_factor_Basin_#2_ <= 1
 low_storage_factor_Basin_#5_ <= 1
 flow_(FlowBoundary_#1,_Basin_#2)_ = 0.011667266834713721
 flow_(Basin_#2,_UserDemand_#3)_ <= 0.017500900252070583
 flow_(UserDemand_#3,_Basin_#5)_ <= 0.017500900252070583
 user_demand_allocated_(UserDemand_#3,_priority_2)_ <= 0.017500900252070583
 user_demand_error_first_(UserDemand_#3,_priority_2)_ <= 1
 user_demand_error_second_(UserDemand_#3,_priority_2)_ <= 1
 average_flow_unit_error_priority_2_ <= 1
end
