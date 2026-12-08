\ File written by HiGHS .lp file handler
min
 obj: +50 flow_(Pump_#3,_Basin_#4)_ 
st
 volume_conservation_Basin_#2_: +1 basin_storage_change_Basin_#2_ -1 flow_(FlowBoundary_#1,_Basin_#2)_ +1 flow_(Basin_#2,_Pump_#3)_ = +0
 volume_conservation_Basin_#4_: +1 basin_storage_change_Basin_#4_ -1 flow_(Pump_#3,_Basin_#4)_ +1 flow_(Basin_#4,_UserDemand_#5)_ +1 flow_(Basin_#4,_UserDemand_#6)_ -1 flow_(UserDemand_#5,_Basin_#4)_ -1 flow_(UserDemand_#6,_Basin_#4)_ = +0
 flow_conservation_pump_Pump_#3_: +1 flow_(Basin_#2,_Pump_#3)_ -1 flow_(Pump_#3,_Basin_#4)_ = +0
 pump_constraint_Pump_#3_: -0.00051731508679996312 low_storage_factor_Basin_#2_ +1 flow_(Basin_#2,_Pump_#3)_ = +0
 user_demand_allocated_sum_constraint_UserDemand_#5_: +1 flow_(Basin_#4,_UserDemand_#5)_ -1 user_demand_allocated_(UserDemand_#5,_priority_1)_ = +0
 user_demand_allocated_sum_constraint_UserDemand_#6_: +1 flow_(Basin_#4,_UserDemand_#6)_ -1 user_demand_allocated_(UserDemand_#6,_priority_1)_ = +0
 user_demand_relative_error_constraint_(UserDemand_#5,_priority_1)_: +1 user_demand_allocated_(UserDemand_#5,_priority_1)_ +0.00012932877169999078 user_demand_error_first_(UserDemand_#5,_priority_1)_ -1 user_demand_relative_error_slack_(UserDemand_#5,_priority_1)_ = +0.00012932877169999078
 user_demand_relative_error_constraint_(UserDemand_#6,_priority_1)_: +1 user_demand_allocated_(UserDemand_#6,_priority_1)_ +0.00012932877169999078 user_demand_error_first_(UserDemand_#6,_priority_1)_ -1 user_demand_relative_error_slack_(UserDemand_#6,_priority_1)_ = +0.00012932877169999078
 user_demand_return_flow_UserDemand_#5_: -0.90000000000000002 flow_(Basin_#4,_UserDemand_#5)_ +1 flow_(UserDemand_#5,_Basin_#4)_ = +0
 user_demand_return_flow_UserDemand_#6_: -0.90000000000000002 flow_(Basin_#4,_UserDemand_#6)_ +1 flow_(UserDemand_#6,_Basin_#4)_ = +0
 average_flow_unit_error_constraint_priority_1_: -0.5 user_demand_error_first_(UserDemand_#5,_priority_1)_ -0.5 user_demand_error_first_(UserDemand_#6,_priority_1)_ +1 average_flow_unit_error_priority_1_ = +0
 user_demand_fairness_error_constraint_(UserDemand_#5,_priority_1)_: -1 user_demand_error_first_(UserDemand_#5,_priority_1)_ +1 user_demand_error_second_(UserDemand_#5,_priority_1)_ -1 user_demand_fairness_error_slack_(UserDemand_#5,_priority_1)_ +1 average_flow_unit_error_priority_1_ = +0
 user_demand_fairness_error_constraint_(UserDemand_#6,_priority_1)_: -1 user_demand_error_first_(UserDemand_#6,_priority_1)_ +1 user_demand_error_second_(UserDemand_#6,_priority_1)_ -1 user_demand_fairness_error_slack_(UserDemand_#6,_priority_1)_ +1 average_flow_unit_error_priority_1_ = +0
bounds
 -0.0035605328505059191 <= basin_storage_change_Basin_#2_
 -0.0048107109769391634 <= basin_storage_change_Basin_#4_
 low_storage_factor_Basin_#2_ <= 1
 low_storage_factor_Basin_#4_ <= 1
 flow_(FlowBoundary_#1,_Basin_#2)_ = 0.00025865754339998156
 flow_(Basin_#2,_Pump_#3)_ free
 flow_(Pump_#3,_Basin_#4)_ free
 flow_(Basin_#4,_UserDemand_#5)_ <= 0.00012932877169999078
 flow_(Basin_#4,_UserDemand_#6)_ <= 0.00012932877169999078
 flow_(UserDemand_#5,_Basin_#4)_ <= 0.00012932877169999078
 flow_(UserDemand_#6,_Basin_#4)_ <= 0.00012932877169999078
 user_demand_allocated_(UserDemand_#5,_priority_1)_ <= 0.00012932877169999078
 user_demand_allocated_(UserDemand_#6,_priority_1)_ <= 0.00012932877169999078
 user_demand_error_first_(UserDemand_#5,_priority_1)_ <= 1
 user_demand_error_first_(UserDemand_#6,_priority_1)_ <= 1
 user_demand_error_second_(UserDemand_#5,_priority_1)_ <= 1
 user_demand_error_second_(UserDemand_#6,_priority_1)_ <= 1
 average_flow_unit_error_priority_1_ <= 1
 flow_change_Pump_#3_ = 0
 flow_change_slack_negative_Pump_#3_ = 0
 flow_change_slack_positive_Pump_#3_ = 0
end
