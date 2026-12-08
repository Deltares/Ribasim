\ File written by HiGHS .lp file handler
min
 obj: +1 flow_change_Pump_#2_ 
st
 volume_conservation_Basin_#1_: +1 basin_storage_change_Basin_#1_ +1 flow_(Basin_#1,_Pump_#2)_ -1 flow_(FlowBoundary_#4,_Basin_#1)_ +1 flow_(Basin_#1,_UserDemand_#5)_ -1 flow_(UserDemand_#5,_Basin_#1)_ = +0
 flow_conservation_pump_Pump_#2_: +1 flow_(Basin_#1,_Pump_#2)_ -1 flow_(Pump_#2,_Terminal_#3)_ = +0
 user_demand_allocated_sum_constraint_UserDemand_#5_: +1 flow_(Basin_#1,_UserDemand_#5)_ -1 user_demand_allocated_(UserDemand_#5,_priority_3)_ = +0
 user_demand_relative_error_constraint_(UserDemand_#5,_priority_3)_: +1 user_demand_allocated_(UserDemand_#5,_priority_3)_ +0.024300000000000002 user_demand_error_first_(UserDemand_#5,_priority_3)_ -1 user_demand_relative_error_slack_(UserDemand_#5,_priority_3)_ = +0.024300000000000002
 user_demand_return_flow_UserDemand_#5_: +1 flow_(UserDemand_#5,_Basin_#1)_ = +0
 flow_demand_allocated_sum_constraint_Pump_#2_: +1 flow_(Basin_#1,_Pump_#2)_ -1 flow_demand_allocated_(Pump_#2,_priority_2)_ -1 flow_demand_allocated_(Pump_#2,_priority_4)_ -1 flow_demand_extra_Pump_#2_ = +0
 flow_demand_relative_error_constraint_(Pump_#2,_priority_2)_: +1 flow_demand_allocated_(Pump_#2,_priority_2)_ +0.016200000000000003 flow_demand_error_first_(Pump_#2,_priority_2)_ -1 flow_demand_relative_error_slack_(Pump_#2,_priority_2)_ = +0.016200000000000003
 flow_demand_relative_error_constraint_(Pump_#2,_priority_4)_: +1 flow_demand_allocated_(Pump_#2,_priority_4)_ +0.024300000000000002 flow_demand_error_first_(Pump_#2,_priority_4)_ -1 flow_demand_relative_error_slack_(Pump_#2,_priority_4)_ = +0.024300000000000002
 storage_constraint_lower_(Basin_#1,_priority_1)_: +1 basin_storage_change_Basin_#1_ +1 level_demand_error_lower_first_(Basin_#1,_priority_1)_ -1 storage_slack_lower_(Basin_#1,_priority_1)_ = +0
 storage_constraint_upper_(Basin_#1,_priority_1)_: -1 basin_storage_change_Basin_#1_ +1 level_demand_error_upper_first_(Basin_#1,_priority_1)_ -1 storage_slack_upper_(Basin_#1,_priority_1)_ = +0
 average_flow_unit_error_constraint_priority_2_: -1 flow_demand_error_first_(Pump_#2,_priority_2)_ +1 average_flow_unit_error_priority_2_ = +0
 average_flow_unit_error_constraint_priority_3_: -1 user_demand_error_first_(UserDemand_#5,_priority_3)_ +1 average_flow_unit_error_priority_3_ = +0
 average_flow_unit_error_constraint_priority_4_: -1 flow_demand_error_first_(Pump_#2,_priority_4)_ +1 average_flow_unit_error_priority_4_ = +0
 user_demand_fairness_error_constraint_(UserDemand_#5,_priority_3)_: -1 user_demand_error_first_(UserDemand_#5,_priority_3)_ +1 user_demand_error_second_(UserDemand_#5,_priority_3)_ -1 user_demand_fairness_error_slack_(UserDemand_#5,_priority_3)_ +1 average_flow_unit_error_priority_3_ = +0
 flow_demand_fairness_error_constraint_(Pump_#2,_priority_2)_: -1 flow_demand_error_first_(Pump_#2,_priority_2)_ +1 flow_demand_error_second_(Pump_#2,_priority_2)_ -1 flow_demand_fairness_error_slack_(Pump_#2,_priority_2)_ +1 average_flow_unit_error_priority_2_ = +0
 flow_demand_fairness_error_constraint_(Pump_#2,_priority_4)_: -1 flow_demand_error_first_(Pump_#2,_priority_4)_ +1 flow_demand_error_second_(Pump_#2,_priority_4)_ -1 flow_demand_fairness_error_slack_(Pump_#2,_priority_4)_ +1 average_flow_unit_error_priority_4_ = +0
 average_storage_unit_error_constraint_(priority_1,_lower)_: -1 level_demand_error_lower_first_(Basin_#1,_priority_1)_ +1 average_storage_unit_error_lower_priority_1_ = +0
 average_storage_unit_error_constraint_(priority_1,_upper)_: -1 level_demand_error_upper_first_(Basin_#1,_priority_1)_ +1 average_storage_unit_error_upper_priority_1_ = +0
 level_demand_fairness_error_constraint_(Basin_#1,_priority_1,_lower)_: -1 level_demand_error_lower_first_(Basin_#1,_priority_1)_ +1 level_demand_error_lower_second_(Basin_#1,_priority_1)_ -1 level_demand_fairness_error_slack_lower_(Basin_#1,_priority_1)_ +1 average_storage_unit_error_lower_priority_1_ = +0
 level_demand_fairness_error_constraint_(Basin_#1,_priority_1,_upper)_: -1 level_demand_error_upper_first_(Basin_#1,_priority_1)_ +1 level_demand_error_upper_second_(Basin_#1,_priority_1)_ -1 level_demand_fairness_error_slack_upper_(Basin_#1,_priority_1)_ +1 average_storage_unit_error_upper_priority_1_ = +0
 flow_change_constraint_(Pump_#2,_sign_minus_1)_: +1 flow_(Basin_#1,_Pump_#2)_ +1 flow_change_Pump_#2_ -1 flow_change_slack_negative_Pump_#2_ = +0.016199999999999999
 flow_change_constraint_(Pump_#2,_sign_1)_: -1 flow_(Basin_#1,_Pump_#2)_ +1 flow_change_Pump_#2_ -1 flow_change_slack_positive_Pump_#2_ = -0.016199999999999999
bounds
 -0.75 <= basin_storage_change_Basin_#1_
 low_storage_factor_Basin_#1_ <= 1
 flow_(Basin_#1,_Pump_#2)_ <= 8.0999999999999996
 flow_(Pump_#2,_Terminal_#3)_ <= 8.0999999999999996
 flow_(FlowBoundary_#4,_Basin_#1)_ = 0.040500000000000001
 flow_(Basin_#1,_UserDemand_#5)_ <= 0.024300000000000002
 flow_(UserDemand_#5,_Basin_#1)_ <= 0.024300000000000002
 user_demand_allocated_(UserDemand_#5,_priority_3)_ <= 0.024300000000000002
 user_demand_error_first_(UserDemand_#5,_priority_3)_ <= 1
 user_demand_error_second_(UserDemand_#5,_priority_3)_ <= 1
 flow_demand_allocated_(Pump_#2,_priority_2)_ <= 0.016200000000000003
 flow_demand_allocated_(Pump_#2,_priority_4)_ <= 0.024300000000000002
 flow_demand_extra_Pump_#2_ <= 8.0999999999999996
 flow_demand_error_first_(Pump_#2,_priority_2)_ <= 1
 flow_demand_error_first_(Pump_#2,_priority_4)_ <= 1
 flow_demand_error_second_(Pump_#2,_priority_2)_ <= 1
 flow_demand_error_second_(Pump_#2,_priority_4)_ <= 1
 storage_slack_upper_(Basin_#1,_priority_1)_ free
 average_flow_unit_error_priority_2_ <= 1
 average_flow_unit_error_priority_3_ <= 1
 average_flow_unit_error_priority_4_ <= 1
end
