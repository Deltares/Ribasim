\ File written by HiGHS .lp file handler
min
 obj: +1 user_demand_error_second_(UserDemand_#3,_priority_2)_ 
st
 volume_conservation_Basin_#2_: +1 basin_storage_change_Basin_#2_ -32400 flow_(FlowBoundary_#1,_Basin_#2)_ +32400 flow_(Basin_#2,_UserDemand_#3)_ = +32.399999999999999
 volume_conservation_Basin_#5_: +1 basin_storage_change_Basin_#5_ -32400 flow_(UserDemand_#3,_Basin_#5)_ = +0
 user_demand_allocated_sum_constraint_UserDemand_#3_: +1 flow_(Basin_#2,_UserDemand_#3)_ -1 user_demand_allocated_(UserDemand_#3,_priority_2)_ = +0
 user_demand_relative_error_constraint_(UserDemand_#3,_priority_2)_: +1 user_demand_allocated_(UserDemand_#3,_priority_2)_ +0.0015 user_demand_error_first_(UserDemand_#3,_priority_2)_ >= +0.0015
 user_demand_return_flow_UserDemand_#3_: -0.20000000000000001 flow_(Basin_#2,_UserDemand_#3)_ +1 flow_(UserDemand_#3,_Basin_#5)_ = +0
 storage_constraint_lower_(Basin_#2,_priority_1)_: +1 basin_storage_change_Basin_#2_ +1 level_demand_error_lower_first_(Basin_#2,_priority_1)_ >= +392
 storage_constraint_lower_(Basin_#5,_priority_1)_: +1 basin_storage_change_Basin_#5_ +1 level_demand_error_lower_first_(Basin_#5,_priority_1)_ >= +500
 storage_constraint_upper_(Basin_#2,_priority_1)_: -1 basin_storage_change_Basin_#2_ +1 level_demand_error_upper_first_(Basin_#2,_priority_1)_ >= -892
 storage_constraint_upper_(Basin_#5,_priority_1)_: -1 basin_storage_change_Basin_#5_ +1 level_demand_error_upper_first_(Basin_#5,_priority_1)_ >= -1000
 average_flow_unit_error_constraint_priority_2_: -1 user_demand_error_first_(UserDemand_#3,_priority_2)_ +1 average_flow_unit_error_priority_2_ = +0
 user_demand_fairness_error_constraint_(UserDemand_#3,_priority_2)_: -1 user_demand_error_first_(UserDemand_#3,_priority_2)_ +1 user_demand_error_second_(UserDemand_#3,_priority_2)_ +1 average_flow_unit_error_priority_2_ >= +0
 average_storage_unit_error_constraint_(priority_1,_lower)_: -1 level_demand_error_lower_first_(Basin_#2,_priority_1)_ -1 level_demand_error_lower_first_(Basin_#5,_priority_1)_ +2 average_storage_unit_error_lower_priority_1_ = +0
 average_storage_unit_error_constraint_(priority_1,_upper)_: -1 level_demand_error_upper_first_(Basin_#2,_priority_1)_ -1 level_demand_error_upper_first_(Basin_#5,_priority_1)_ +2 average_storage_unit_error_upper_priority_1_ = +0
 level_demand_fairness_error_constraint_(Basin_#2,_priority_1,_lower)_: -1 level_demand_error_lower_first_(Basin_#2,_priority_1)_ +1 level_demand_error_lower_second_(Basin_#2,_priority_1)_ +1 average_storage_unit_error_lower_priority_1_ >= +0
 level_demand_fairness_error_constraint_(Basin_#5,_priority_1,_lower)_: -1 level_demand_error_lower_first_(Basin_#5,_priority_1)_ +1 level_demand_error_lower_second_(Basin_#5,_priority_1)_ +1 average_storage_unit_error_lower_priority_1_ >= +0
 level_demand_fairness_error_constraint_(Basin_#2,_priority_1,_upper)_: -1 level_demand_error_upper_first_(Basin_#2,_priority_1)_ +1 level_demand_error_upper_second_(Basin_#2,_priority_1)_ +1 average_storage_unit_error_upper_priority_1_ >= +0
 level_demand_fairness_error_constraint_(Basin_#5,_priority_1,_upper)_: -1 level_demand_error_upper_first_(Basin_#5,_priority_1)_ +1 level_demand_error_upper_second_(Basin_#5,_priority_1)_ +1 average_storage_unit_error_upper_priority_1_ >= +0
bounds
 -608 <= basin_storage_change_Basin_#2_
 -500 <= basin_storage_change_Basin_#5_
 low_storage_factor_Basin_#2_ <= 1
 low_storage_factor_Basin_#5_ <= 1
 flow_(FlowBoundary_#1,_Basin_#2)_ = 0.001
 flow_(Basin_#2,_UserDemand_#3)_ <= 0.0015
 flow_(UserDemand_#3,_Basin_#5)_ <= 0.0015
 user_demand_allocated_(UserDemand_#3,_priority_2)_ <= 0.0015
 user_demand_error_first_(UserDemand_#3,_priority_2)_ <= 1
 user_demand_error_second_(UserDemand_#3,_priority_2)_ <= 1
 average_flow_unit_error_priority_2_ <= 1
end
