\ File written by HiGHS .lp file handler
min
 obj: +1 flow_change_Pump_#3_ 
st
 volume_conservation_Basin_#2_: +1 basin_storage_change_Basin_#2_ -32400 flow_(FlowBoundary_#1,_Basin_#2)_ +32400 flow_(Basin_#2,_Pump_#3)_ = +0
 volume_conservation_Basin_#4_: +1 basin_storage_change_Basin_#4_ -32400 flow_(Pump_#3,_Basin_#4)_ +32400 flow_(Basin_#4,_UserDemand_#7)_ -32400 flow_(UserDemand_#7,_Basin_#4)_ = +0
 flow_conservation_pump_Pump_#3_: +1 flow_(Basin_#2,_Pump_#3)_ -1 flow_(Pump_#3,_Basin_#4)_ = +0
 user_demand_allocated_sum_constraint_UserDemand_#7_: +1 flow_(Basin_#4,_UserDemand_#7)_ -1 user_demand_allocated_(UserDemand_#7,_priority_1)_ -1 user_demand_allocated_(UserDemand_#7,_priority_2)_ = +0
 user_demand_relative_error_constraint_(UserDemand_#7,_priority_1)_: +1 user_demand_allocated_(UserDemand_#7,_priority_1)_ +0.00020000000000000001 user_demand_error_first_(UserDemand_#7,_priority_1)_ >= +0.00020000000000000001
 user_demand_relative_error_constraint_(UserDemand_#7,_priority_2)_: +1 user_demand_allocated_(UserDemand_#7,_priority_2)_ +0.00050000000000000001 user_demand_error_first_(UserDemand_#7,_priority_2)_ >= +0.00050000000000000001
 user_demand_return_flow_UserDemand_#7_: -0.5 flow_(Basin_#4,_UserDemand_#7)_ +1 flow_(UserDemand_#7,_Basin_#4)_ = +0
 flow_demand_allocated_sum_constraint_Pump_#3_: +1 flow_(Basin_#2,_Pump_#3)_ -1 flow_demand_allocated_(Pump_#3,_priority_2)_ -1 flow_demand_extra_Pump_#3_ = +0
 flow_demand_relative_error_constraint_(Pump_#3,_priority_2)_: +1 flow_demand_allocated_(Pump_#3,_priority_2)_ +0.00050000000000000001 flow_demand_error_first_(Pump_#3,_priority_2)_ >= +0.00050000000000000001
 storage_constraint_lower_(Basin_#2,_priority_3)_: +1 basin_storage_change_Basin_#2_ +1 level_demand_error_lower_first_(Basin_#2,_priority_3)_ >= -200
 storage_constraint_upper_(Basin_#2,_priority_3)_: -1 basin_storage_change_Basin_#2_ +1 level_demand_error_upper_first_(Basin_#2,_priority_3)_ >= +0
 average_flow_unit_error_constraint_priority_1_: -1 user_demand_error_first_(UserDemand_#7,_priority_1)_ +1 average_flow_unit_error_priority_1_ = +0
 average_flow_unit_error_constraint_priority_2_: -0.5 user_demand_error_first_(UserDemand_#7,_priority_2)_ -0.5 flow_demand_error_first_(Pump_#3,_priority_2)_ +1 average_flow_unit_error_priority_2_ = +0
 user_demand_fairness_error_constraint_(UserDemand_#7,_priority_1)_: -1 user_demand_error_first_(UserDemand_#7,_priority_1)_ +1 user_demand_error_second_(UserDemand_#7,_priority_1)_ +1 average_flow_unit_error_priority_1_ >= +0
 user_demand_fairness_error_constraint_(UserDemand_#7,_priority_2)_: -1 user_demand_error_first_(UserDemand_#7,_priority_2)_ +1 user_demand_error_second_(UserDemand_#7,_priority_2)_ +1 average_flow_unit_error_priority_2_ >= +0
 flow_demand_fairness_error_constraint_(Pump_#3,_priority_2)_: -1 flow_demand_error_first_(Pump_#3,_priority_2)_ +1 flow_demand_error_second_(Pump_#3,_priority_2)_ +1 average_flow_unit_error_priority_2_ >= +0
 average_storage_unit_error_constraint_(priority_3,_lower)_: -1 level_demand_error_lower_first_(Basin_#2,_priority_3)_ +1 average_storage_unit_error_lower_priority_3_ = +0
 average_storage_unit_error_constraint_(priority_3,_upper)_: -1 level_demand_error_upper_first_(Basin_#2,_priority_3)_ +1 average_storage_unit_error_upper_priority_3_ = +0
 level_demand_fairness_error_constraint_(Basin_#2,_priority_3,_lower)_: -1 level_demand_error_lower_first_(Basin_#2,_priority_3)_ +1 level_demand_error_lower_second_(Basin_#2,_priority_3)_ +1 average_storage_unit_error_lower_priority_3_ >= +0
 level_demand_fairness_error_constraint_(Basin_#2,_priority_3,_upper)_: -1 level_demand_error_upper_first_(Basin_#2,_priority_3)_ +1 level_demand_error_upper_second_(Basin_#2,_priority_3)_ +1 average_storage_unit_error_upper_priority_3_ >= +0
 flow_change_constraint_(Pump_#3,_sign_minus_1)_: +1 flow_(Basin_#2,_Pump_#3)_ +1 flow_change_Pump_#3_ >= +0.001
 flow_change_constraint_(Pump_#3,_sign_1)_: -1 flow_(Basin_#2,_Pump_#3)_ +1 flow_change_Pump_#3_ >= -0.001
bounds
 -700 <= basin_storage_change_Basin_#2_
 -1335.1000000000001 <= basin_storage_change_Basin_#4_
 low_storage_factor_Basin_#2_ <= 1
 low_storage_factor_Basin_#4_ <= 1
 flow_(FlowBoundary_#1,_Basin_#2)_ = 0.001
 flow_(Basin_#2,_Pump_#3)_ <= 1
 flow_(Pump_#3,_Basin_#4)_ <= 1
 flow_(Basin_#4,_UserDemand_#7)_ <= 0.00069999999999999999
 flow_(UserDemand_#7,_Basin_#4)_ <= 0.00069999999999999999
 user_demand_allocated_(UserDemand_#7,_priority_1)_ <= 0.00020000000000000001
 user_demand_allocated_(UserDemand_#7,_priority_2)_ <= 0.00050000000000000001
 user_demand_error_first_(UserDemand_#7,_priority_1)_ <= 1
 user_demand_error_first_(UserDemand_#7,_priority_2)_ <= 1
 user_demand_error_second_(UserDemand_#7,_priority_1)_ <= 1
 user_demand_error_second_(UserDemand_#7,_priority_2)_ <= 1
 flow_demand_allocated_(Pump_#3,_priority_2)_ <= 0.00050000000000000001
 flow_demand_extra_Pump_#3_ <= 1
 flow_demand_error_first_(Pump_#3,_priority_2)_ <= 1
 flow_demand_error_second_(Pump_#3,_priority_2)_ <= 1
 average_flow_unit_error_priority_1_ <= 1
 average_flow_unit_error_priority_2_ <= 1
end
