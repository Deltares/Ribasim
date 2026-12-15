\ File written by HiGHS .lp file handler
min
 obj: +1 flow_change_Pump_#3_ 
st
 volume_conservation_Basin_#2_: +1 basin_storage_change_Basin_#2_ -1 flow_(FlowBoundary_#1,_Basin_#2)_ +1 flow_(Basin_#2,_Pump_#3)_ = +0
 volume_conservation_Basin_#4_: +1 basin_storage_change_Basin_#4_ -1 flow_(Pump_#3,_Basin_#4)_ +1 flow_(Basin_#4,_UserDemand_#7)_ -1 flow_(UserDemand_#7,_Basin_#4)_ = +0
 flow_conservation_pump_Pump_#3_: +1 flow_(Basin_#2,_Pump_#3)_ -1 flow_(Pump_#3,_Basin_#4)_ = +0
 user_demand_allocated_sum_constraint_UserDemand_#7_: +1 flow_(Basin_#4,_UserDemand_#7)_ -1 user_demand_allocated_(UserDemand_#7,_priority_1)_ -1 user_demand_allocated_(UserDemand_#7,_priority_2)_ = +0
 user_demand_relative_error_constraint_(UserDemand_#7,_priority_1)_: +1 user_demand_allocated_(UserDemand_#7,_priority_1)_ +0.00025403023077352792 user_demand_error_first_(UserDemand_#7,_priority_1)_ -1 user_demand_relative_error_slack_(UserDemand_#7,_priority_1)_ = +0.00025403023077352792
 user_demand_relative_error_constraint_(UserDemand_#7,_priority_2)_: +1 user_demand_allocated_(UserDemand_#7,_priority_2)_ +0.00063507557693381976 user_demand_error_first_(UserDemand_#7,_priority_2)_ -1 user_demand_relative_error_slack_(UserDemand_#7,_priority_2)_ = +0.00063507557693381976
 user_demand_return_flow_UserDemand_#7_: -0.5 flow_(Basin_#4,_UserDemand_#7)_ +1 flow_(UserDemand_#7,_Basin_#4)_ = +0
 flow_demand_allocated_sum_constraint_Pump_#3_: +1 flow_(Basin_#2,_Pump_#3)_ -1 flow_demand_allocated_(Pump_#3,_priority_2)_ -1 flow_demand_extra_Pump_#3_ = +0
 flow_demand_relative_error_constraint_(Pump_#3,_priority_2)_: +1 flow_demand_allocated_(Pump_#3,_priority_2)_ +0.00063507557693381976 flow_demand_error_first_(Pump_#3,_priority_2)_ -1 flow_demand_relative_error_slack_(Pump_#3,_priority_2)_ = +0.00063507557693381976
 storage_constraint_lower_(Basin_#2,_priority_3)_: +1 basin_storage_change_Basin_#2_ +1 level_demand_error_lower_first_(Basin_#2,_priority_3)_ -1 storage_slack_lower_(Basin_#2,_priority_3)_ = -0.0078404392214051835
 storage_constraint_upper_(Basin_#2,_priority_3)_: -1 basin_storage_change_Basin_#2_ +1 level_demand_error_upper_first_(Basin_#2,_priority_3)_ -1 storage_slack_upper_(Basin_#2,_priority_3)_ = +0
 average_flow_unit_error_constraint_priority_1_: -1 user_demand_error_first_(UserDemand_#7,_priority_1)_ +1 average_flow_unit_error_priority_1_ = +0
 average_flow_unit_error_constraint_priority_2_: -0.5 user_demand_error_first_(UserDemand_#7,_priority_2)_ -0.5 flow_demand_error_first_(Pump_#3,_priority_2)_ +1 average_flow_unit_error_priority_2_ = +0
 user_demand_fairness_error_constraint_(UserDemand_#7,_priority_1)_: -1 user_demand_error_first_(UserDemand_#7,_priority_1)_ +1 user_demand_error_second_(UserDemand_#7,_priority_1)_ -1 user_demand_fairness_error_slack_(UserDemand_#7,_priority_1)_ +1 average_flow_unit_error_priority_1_ = +0
 user_demand_fairness_error_constraint_(UserDemand_#7,_priority_2)_: -1 user_demand_error_first_(UserDemand_#7,_priority_2)_ +1 user_demand_error_second_(UserDemand_#7,_priority_2)_ -1 user_demand_fairness_error_slack_(UserDemand_#7,_priority_2)_ +1 average_flow_unit_error_priority_2_ = +0
 flow_demand_fairness_error_constraint_(Pump_#3,_priority_2)_: -1 flow_demand_error_first_(Pump_#3,_priority_2)_ +1 flow_demand_error_second_(Pump_#3,_priority_2)_ -1 flow_demand_fairness_error_slack_(Pump_#3,_priority_2)_ +1 average_flow_unit_error_priority_2_ = +0
 average_storage_unit_error_constraint_(priority_3,_lower)_: -1 level_demand_error_lower_first_(Basin_#2,_priority_3)_ +1 average_storage_unit_error_lower_priority_3_ = +0
 average_storage_unit_error_constraint_(priority_3,_upper)_: -1 level_demand_error_upper_first_(Basin_#2,_priority_3)_ +1 average_storage_unit_error_upper_priority_3_ = +0
 level_demand_fairness_error_constraint_(Basin_#2,_priority_3,_lower)_: -1 level_demand_error_lower_first_(Basin_#2,_priority_3)_ +1 level_demand_error_lower_second_(Basin_#2,_priority_3)_ -1 level_demand_fairness_error_slack_lower_(Basin_#2,_priority_3)_ +1 average_storage_unit_error_lower_priority_3_ = +0
 level_demand_fairness_error_constraint_(Basin_#2,_priority_3,_upper)_: -1 level_demand_error_upper_first_(Basin_#2,_priority_3)_ +1 level_demand_error_upper_second_(Basin_#2,_priority_3)_ -1 level_demand_fairness_error_slack_upper_(Basin_#2,_priority_3)_ +1 average_storage_unit_error_upper_priority_3_ = +0
 flow_change_constraint_(Pump_#3,_sign_minus_1)_: +1 flow_(Basin_#2,_Pump_#3)_ +1 flow_change_Pump_#3_ -1 flow_change_slack_negative_Pump_#3_ = +0.0012701511538676395
 flow_change_constraint_(Pump_#3,_sign_1)_: -1 flow_(Basin_#2,_Pump_#3)_ +1 flow_change_Pump_#3_ -1 flow_change_slack_positive_Pump_#3_ = -0.0012701511538676395
bounds
 -0.027441537274918139 <= basin_storage_change_Basin_#2_
 -0.052338852022490293 <= basin_storage_change_Basin_#4_
 low_storage_factor_Basin_#2_ <= 1
 low_storage_factor_Basin_#4_ <= 1
 flow_(FlowBoundary_#1,_Basin_#2)_ = 0.0012701511538676395
 flow_(Basin_#2,_Pump_#3)_ <= 1.2701511538676395
 flow_(Pump_#3,_Basin_#4)_ <= 1.2701511538676395
 flow_(Basin_#4,_UserDemand_#7)_ <= 0.00088910580770734768
 flow_(UserDemand_#7,_Basin_#4)_ <= 0.00088910580770734768
 user_demand_allocated_(UserDemand_#7,_priority_1)_ <= 0.00025403023077352792
 user_demand_allocated_(UserDemand_#7,_priority_2)_ <= 0.00063507557693381976
 user_demand_error_first_(UserDemand_#7,_priority_1)_ <= 1
 user_demand_error_first_(UserDemand_#7,_priority_2)_ <= 1
 user_demand_error_second_(UserDemand_#7,_priority_1)_ <= 1
 user_demand_error_second_(UserDemand_#7,_priority_2)_ <= 1
 flow_demand_allocated_(Pump_#3,_priority_2)_ <= 0.00063507557693381976
 flow_demand_extra_Pump_#3_ <= 1.2701511538676395
 flow_demand_error_first_(Pump_#3,_priority_2)_ <= 1
 flow_demand_error_second_(Pump_#3,_priority_2)_ <= 1
 average_flow_unit_error_priority_1_ <= 1
 average_flow_unit_error_priority_2_ <= 1
end
