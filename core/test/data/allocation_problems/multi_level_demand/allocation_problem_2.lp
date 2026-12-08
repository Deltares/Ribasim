\ File written by HiGHS .lp file handler
min
 obj: +1 level_demand_error_lower_second_(Basin_#2,_priority_3)_ +1 level_demand_error_upper_second_(Basin_#2,_priority_3)_ 
st
 volume_conservation_Basin_#2_: +1 basin_storage_change_Basin_#2_ -1 flow_(FlowBoundary_#1,_Basin_#2)_ +1 flow_(Basin_#2,_UserDemand_#4)_ -1 flow_(UserDemand_#4,_Basin_#2)_ = +0
 user_demand_allocated_sum_constraint_UserDemand_#4_: +1 flow_(Basin_#2,_UserDemand_#4)_ -1 user_demand_allocated_(UserDemand_#4,_priority_2)_ = +0
 user_demand_relative_error_constraint_(UserDemand_#4,_priority_2)_: +1 user_demand_allocated_(UserDemand_#4,_priority_2)_ +0.0069658925016589258 user_demand_error_first_(UserDemand_#4,_priority_2)_ -1 user_demand_relative_error_slack_(UserDemand_#4,_priority_2)_ = +0.0069658925016589258
 user_demand_return_flow_UserDemand_#4_: +1 flow_(UserDemand_#4,_Basin_#2)_ = +0
 storage_constraint_lower_(Basin_#2,_priority_1)_: +1 basin_storage_change_Basin_#2_ +1 level_demand_error_lower_first_(Basin_#2,_priority_1)_ -1 storage_slack_lower_(Basin_#2,_priority_1)_ = -0.39814200398142013
 storage_constraint_lower_(Basin_#2,_priority_3)_: +1 basin_storage_change_Basin_#2_ +1 level_demand_error_lower_first_(Basin_#2,_priority_3)_ -1 storage_slack_lower_(Basin_#2,_priority_3)_ = -0.19641672196416732
 storage_constraint_upper_(Basin_#2,_priority_1)_: -1 basin_storage_change_Basin_#2_ +1 level_demand_error_upper_first_(Basin_#2,_priority_1)_ -1 storage_slack_upper_(Basin_#2,_priority_1)_ = -0.1911081619110816
 storage_constraint_upper_(Basin_#2,_priority_3)_: -1 basin_storage_change_Basin_#2_ +1 level_demand_error_upper_first_(Basin_#2,_priority_3)_ -1 storage_slack_upper_(Basin_#2,_priority_3)_ = +0
 average_flow_unit_error_constraint_priority_2_: -1 user_demand_error_first_(UserDemand_#4,_priority_2)_ +1 average_flow_unit_error_priority_2_ = +0
 user_demand_fairness_error_constraint_(UserDemand_#4,_priority_2)_: -1 user_demand_error_first_(UserDemand_#4,_priority_2)_ +1 user_demand_error_second_(UserDemand_#4,_priority_2)_ -1 user_demand_fairness_error_slack_(UserDemand_#4,_priority_2)_ +1 average_flow_unit_error_priority_2_ = +0
 average_storage_unit_error_constraint_(priority_1,_lower)_: -1 level_demand_error_lower_first_(Basin_#2,_priority_1)_ +1 average_storage_unit_error_lower_priority_1_ = +0
 average_storage_unit_error_constraint_(priority_3,_lower)_: -1 level_demand_error_lower_first_(Basin_#2,_priority_3)_ +1 average_storage_unit_error_lower_priority_3_ = +0
 average_storage_unit_error_constraint_(priority_1,_upper)_: -1 level_demand_error_upper_first_(Basin_#2,_priority_1)_ +1 average_storage_unit_error_upper_priority_1_ = +0
 average_storage_unit_error_constraint_(priority_3,_upper)_: -1 level_demand_error_upper_first_(Basin_#2,_priority_3)_ +1 average_storage_unit_error_upper_priority_3_ = +0
 level_demand_fairness_error_constraint_(Basin_#2,_priority_1,_lower)_: -1 level_demand_error_lower_first_(Basin_#2,_priority_1)_ +1 level_demand_error_lower_second_(Basin_#2,_priority_1)_ -1 level_demand_fairness_error_slack_lower_(Basin_#2,_priority_1)_ +1 average_storage_unit_error_lower_priority_1_ = +0
 level_demand_fairness_error_constraint_(Basin_#2,_priority_3,_lower)_: -1 level_demand_error_lower_first_(Basin_#2,_priority_3)_ +1 level_demand_error_lower_second_(Basin_#2,_priority_3)_ -1 level_demand_fairness_error_slack_lower_(Basin_#2,_priority_3)_ +1 average_storage_unit_error_lower_priority_3_ = +0
 level_demand_fairness_error_constraint_(Basin_#2,_priority_1,_upper)_: -1 level_demand_error_upper_first_(Basin_#2,_priority_1)_ +1 level_demand_error_upper_second_(Basin_#2,_priority_1)_ -1 level_demand_fairness_error_slack_upper_(Basin_#2,_priority_1)_ +1 average_storage_unit_error_upper_priority_1_ = +0
 level_demand_fairness_error_constraint_(Basin_#2,_priority_3,_upper)_: -1 level_demand_error_upper_first_(Basin_#2,_priority_3)_ +1 level_demand_error_upper_second_(Basin_#2,_priority_3)_ -1 level_demand_fairness_error_slack_upper_(Basin_#2,_priority_3)_ +1 average_storage_unit_error_upper_priority_3_ = +0
bounds
 -1.0325149303251495 <= basin_storage_change_Basin_#2_
 low_storage_factor_Basin_#2_ <= 1
 flow_(FlowBoundary_#1,_Basin_#2)_ = 0.0069658925016589258
 flow_(Basin_#2,_UserDemand_#4)_ <= 0.0069658925016589258
 flow_(UserDemand_#4,_Basin_#2)_ <= 0.0069658925016589258
 user_demand_allocated_(UserDemand_#4,_priority_2)_ <= 0.0069658925016589258
 user_demand_error_first_(UserDemand_#4,_priority_2)_ <= 1
 user_demand_error_second_(UserDemand_#4,_priority_2)_ <= 1
 average_flow_unit_error_priority_2_ <= 1
end
