\ File written by HiGHS .lp file handler
min
 obj: +1 flow_(Outlet_#3,_Basin_#13)_ 
st
 volume_conservation_Basin_#13_: +1 basin_storage_change_Basin_#13_ -1 flow_(Outlet_#3,_Basin_#13)_ -1 flow_(Pump_#6,_Basin_#13)_ +1 flow_(Basin_#13,_UserDemand_#14)_ -1 flow_(UserDemand_#14,_Basin_#13)_ = +0
 user_demand_allocated_sum_constraint_UserDemand_#14_: +1 flow_(Basin_#13,_UserDemand_#14)_ -1 user_demand_allocated_(UserDemand_#14,_priority_3)_ = +0
 user_demand_relative_error_constraint_(UserDemand_#14,_priority_3)_: +1 user_demand_allocated_(UserDemand_#14,_priority_3)_ +0.019439999999999999 user_demand_error_first_(UserDemand_#14,_priority_3)_ -1 user_demand_relative_error_slack_(UserDemand_#14,_priority_3)_ = +0.019439999999999999
 user_demand_return_flow_UserDemand_#14_: +1 flow_(UserDemand_#14,_Basin_#13)_ = +0
 storage_constraint_lower_(Basin_#13,_priority_2)_: +1 basin_storage_change_Basin_#13_ +1 level_demand_error_lower_first_(Basin_#13,_priority_2)_ -1 storage_slack_lower_(Basin_#13,_priority_2)_ = +0
 storage_constraint_upper_(Basin_#13,_priority_2)_: -1 basin_storage_change_Basin_#13_ +1 level_demand_error_upper_first_(Basin_#13,_priority_2)_ -1 storage_slack_upper_(Basin_#13,_priority_2)_ = -0.10000000000000014
 average_flow_unit_error_constraint_priority_3_: -1 user_demand_error_first_(UserDemand_#14,_priority_3)_ +1 average_flow_unit_error_priority_3_ = +0
 user_demand_fairness_error_constraint_(UserDemand_#14,_priority_3)_: -1 user_demand_error_first_(UserDemand_#14,_priority_3)_ +1 user_demand_error_second_(UserDemand_#14,_priority_3)_ -1 user_demand_fairness_error_slack_(UserDemand_#14,_priority_3)_ +1 average_flow_unit_error_priority_3_ = +0
 average_storage_unit_error_constraint_(priority_2,_lower)_: -1 level_demand_error_lower_first_(Basin_#13,_priority_2)_ +1 average_storage_unit_error_lower_priority_2_ = +0
 average_storage_unit_error_constraint_(priority_2,_upper)_: -1 level_demand_error_upper_first_(Basin_#13,_priority_2)_ +1 average_storage_unit_error_upper_priority_2_ = +0
 level_demand_fairness_error_constraint_(Basin_#13,_priority_2,_lower)_: -1 level_demand_error_lower_first_(Basin_#13,_priority_2)_ +1 level_demand_error_lower_second_(Basin_#13,_priority_2)_ -1 level_demand_fairness_error_slack_lower_(Basin_#13,_priority_2)_ +1 average_storage_unit_error_lower_priority_2_ = +0
 level_demand_fairness_error_constraint_(Basin_#13,_priority_2,_upper)_: -1 level_demand_error_upper_first_(Basin_#13,_priority_2)_ +1 level_demand_error_upper_second_(Basin_#13,_priority_2)_ -1 level_demand_fairness_error_slack_upper_(Basin_#13,_priority_2)_ +1 average_storage_unit_error_upper_priority_2_ = +0
bounds
 -1 <= basin_storage_change_Basin_#13_
 low_storage_factor_Basin_#13_ <= 1
 flow_(Outlet_#3,_Basin_#13)_ = 0
 flow_(Pump_#6,_Basin_#13)_ = 0.019439999999999999
 flow_(Basin_#13,_UserDemand_#14)_ <= 0.019439999999999999
 flow_(UserDemand_#14,_Basin_#13)_ <= 0.019439999999999999
 user_demand_allocated_(UserDemand_#14,_priority_3)_ <= 0.019439999999999999
 user_demand_error_first_(UserDemand_#14,_priority_3)_ <= 1
 user_demand_error_second_(UserDemand_#14,_priority_3)_ <= 1
 average_flow_unit_error_priority_3_ <= 1
end
