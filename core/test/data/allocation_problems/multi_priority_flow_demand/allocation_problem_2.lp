\ File written by HiGHS .lp file handler
min
 obj: +1 flow_change_Pump_#2_ 
st
 volume_conservation_Basin_#1_: +1 basin_storage_change_Basin_#1_ +32400 flow_(Basin_#1,_Pump_#2)_ -32400 flow_(FlowBoundary_#4,_Basin_#1)_ +32400 flow_(Basin_#1,_UserDemand_#5)_ -32400 flow_(UserDemand_#5,_Basin_#1)_ = +0
 flow_conservation_pump_Pump_#2_: +1 flow_(Basin_#1,_Pump_#2)_ -1 flow_(Pump_#2,_Terminal_#3)_ = +0
 user_demand_allocated_sum_constraint_UserDemand_#5_: +1 flow_(Basin_#1,_UserDemand_#5)_ -1 user_demand_allocated_(UserDemand_#5,_priority_3)_ = +0
 user_demand_relative_error_constraint_(UserDemand_#5,_priority_3)_: +1 user_demand_allocated_(UserDemand_#5,_priority_3)_ +0.0030000000000000001 user_demand_error_first_(UserDemand_#5,_priority_3)_ >= +0.0030000000000000001
 user_demand_return_flow_UserDemand_#5_: +1 flow_(UserDemand_#5,_Basin_#1)_ = +0
 flow_demand_allocated_sum_constraint_Pump_#2_: +1 flow_(Basin_#1,_Pump_#2)_ -1 flow_demand_allocated_(Pump_#2,_priority_2)_ -1 flow_demand_allocated_(Pump_#2,_priority_4)_ -1 flow_demand_extra_Pump_#2_ = +0
 flow_demand_relative_error_constraint_(Pump_#2,_priority_2)_: +1 flow_demand_allocated_(Pump_#2,_priority_2)_ +0.002 flow_demand_error_first_(Pump_#2,_priority_2)_ >= +0.002
 flow_demand_relative_error_constraint_(Pump_#2,_priority_4)_: +1 flow_demand_allocated_(Pump_#2,_priority_4)_ +0.0030000000000000001 flow_demand_error_first_(Pump_#2,_priority_4)_ >= +0.0030000000000000001
 storage_constraint_lower_(Basin_#1,_priority_1)_: +1 basin_storage_change_Basin_#1_ +1 level_demand_error_lower_first_(Basin_#1,_priority_1)_ >= +0
 average_flow_unit_error_constraint_priority_2_: -1 flow_demand_error_first_(Pump_#2,_priority_2)_ +1 average_flow_unit_error_priority_2_ = +0
 average_flow_unit_error_constraint_priority_3_: -1 user_demand_error_first_(UserDemand_#5,_priority_3)_ +1 average_flow_unit_error_priority_3_ = +0
 average_flow_unit_error_constraint_priority_4_: -1 flow_demand_error_first_(Pump_#2,_priority_4)_ +1 average_flow_unit_error_priority_4_ = +0
 user_demand_fairness_error_constraint_(UserDemand_#5,_priority_3)_: -1 user_demand_error_first_(UserDemand_#5,_priority_3)_ +1 user_demand_error_second_(UserDemand_#5,_priority_3)_ +1 average_flow_unit_error_priority_3_ >= +0
 flow_demand_fairness_error_constraint_(Pump_#2,_priority_2)_: -1 flow_demand_error_first_(Pump_#2,_priority_2)_ +1 flow_demand_error_second_(Pump_#2,_priority_2)_ +1 average_flow_unit_error_priority_2_ >= +0
 flow_demand_fairness_error_constraint_(Pump_#2,_priority_4)_: -1 flow_demand_error_first_(Pump_#2,_priority_4)_ +1 flow_demand_error_second_(Pump_#2,_priority_4)_ +1 average_flow_unit_error_priority_4_ >= +0
 average_storage_unit_error_constraint_(priority_1,_lower)_: -1 level_demand_error_lower_first_(Basin_#1,_priority_1)_ +1 average_storage_unit_error_lower_priority_1_ = +0
 average_storage_unit_error_constraint_(priority_1,_upper)_: -1 level_demand_error_upper_first_(Basin_#1,_priority_1)_ +1 average_storage_unit_error_upper_priority_1_ = +0
 level_demand_fairness_error_constraint_(Basin_#1,_priority_1,_lower)_: -1 level_demand_error_lower_first_(Basin_#1,_priority_1)_ +1 level_demand_error_lower_second_(Basin_#1,_priority_1)_ +1 average_storage_unit_error_lower_priority_1_ >= +0
 level_demand_fairness_error_constraint_(Basin_#1,_priority_1,_upper)_: -1 level_demand_error_upper_first_(Basin_#1,_priority_1)_ +1 level_demand_error_upper_second_(Basin_#1,_priority_1)_ +1 average_storage_unit_error_upper_priority_1_ >= +0
 flow_change_constraint_(Pump_#2,_sign_minus_1)_: +1 flow_(Basin_#1,_Pump_#2)_ +1 flow_change_Pump_#2_ >= +0.0019999999999999996
 flow_change_constraint_(Pump_#2,_sign_1)_: -1 flow_(Basin_#1,_Pump_#2)_ +1 flow_change_Pump_#2_ >= -0.0019999999999999996
bounds
 -3000 <= basin_storage_change_Basin_#1_
 low_storage_factor_Basin_#1_ <= 1
 flow_(Basin_#1,_Pump_#2)_ <= 1
 flow_(Pump_#2,_Terminal_#3)_ <= 1
 flow_(FlowBoundary_#4,_Basin_#1)_ = 0.0050000000000000001
 flow_(Basin_#1,_UserDemand_#5)_ <= 0.0030000000000000001
 flow_(UserDemand_#5,_Basin_#1)_ <= 0.0030000000000000001
 user_demand_allocated_(UserDemand_#5,_priority_3)_ <= 0.0030000000000000001
 user_demand_error_first_(UserDemand_#5,_priority_3)_ <= 1
 user_demand_error_second_(UserDemand_#5,_priority_3)_ <= 1
 flow_demand_allocated_(Pump_#2,_priority_2)_ <= 0.002
 flow_demand_allocated_(Pump_#2,_priority_4)_ <= 0.0030000000000000001
 flow_demand_extra_Pump_#2_ <= 1
 flow_demand_error_first_(Pump_#2,_priority_2)_ <= 1
 flow_demand_error_first_(Pump_#2,_priority_4)_ <= 1
 flow_demand_error_second_(Pump_#2,_priority_2)_ <= 1
 flow_demand_error_second_(Pump_#2,_priority_4)_ <= 1
 average_flow_unit_error_priority_2_ <= 1
 average_flow_unit_error_priority_3_ <= 1
 average_flow_unit_error_priority_4_ <= 1
end
