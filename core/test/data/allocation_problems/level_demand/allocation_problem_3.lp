\ File written by HiGHS .lp file handler
min
 obj: +1 level_demand_error_lower_second_(Basin_#7,_priority_1)_ +1 level_demand_error_upper_second_(Basin_#7,_priority_1)_ 
st
 volume_conservation_Basin_#7_: +1 basin_storage_change_Basin_#7_ = +0
 storage_constraint_lower_(Basin_#7,_priority_1)_: +1 basin_storage_change_Basin_#7_ +1 level_demand_error_lower_first_(Basin_#7,_priority_1)_ -1 storage_slack_lower_(Basin_#7,_priority_1)_ = -0.2857142857142857
 storage_constraint_upper_(Basin_#7,_priority_1)_: -1 basin_storage_change_Basin_#7_ +1 level_demand_error_upper_first_(Basin_#7,_priority_1)_ -1 storage_slack_upper_(Basin_#7,_priority_1)_ = +0
 average_storage_unit_error_constraint_(priority_1,_lower)_: -1 level_demand_error_lower_first_(Basin_#7,_priority_1)_ +1 average_storage_unit_error_lower_priority_1_ = +0
 average_storage_unit_error_constraint_(priority_1,_upper)_: -1 level_demand_error_upper_first_(Basin_#7,_priority_1)_ +1 average_storage_unit_error_upper_priority_1_ = +0
 level_demand_fairness_error_constraint_(Basin_#7,_priority_1,_lower)_: -1 level_demand_error_lower_first_(Basin_#7,_priority_1)_ +1 level_demand_error_lower_second_(Basin_#7,_priority_1)_ -1 level_demand_fairness_error_slack_lower_(Basin_#7,_priority_1)_ +1 average_storage_unit_error_lower_priority_1_ = +0
 level_demand_fairness_error_constraint_(Basin_#7,_priority_1,_upper)_: -1 level_demand_error_upper_first_(Basin_#7,_priority_1)_ +1 level_demand_error_upper_second_(Basin_#7,_priority_1)_ -1 level_demand_fairness_error_slack_upper_(Basin_#7,_priority_1)_ +1 average_storage_unit_error_upper_priority_1_ = +0
bounds
 -0.5714285714285714 <= basin_storage_change_Basin_#7_
 low_storage_factor_Basin_#7_ <= 1
 storage_slack_upper_(Basin_#7,_priority_1)_ free
end
