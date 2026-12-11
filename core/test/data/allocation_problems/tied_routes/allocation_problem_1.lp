\ File written by HiGHS .lp file handler
min
 obj: +1 flow_change_Pump_#7_ +1.01 flow_change_Pump_#8_ 
st
 volume_conservation_Basin_#1_: +1 basin_storage_change_Basin_#1_ +32400 flow_(Basin_#1,_UserDemand_#2)_ -32400 flow_(UserDemand_#2,_Basin_#1)_ -32400 flow_(Pump_#7,_Basin_#1)_ -32400 flow_(Pump_#8,_Basin_#1)_ = +0
 volume_conservation_Basin_#5_: +1 basin_storage_change_Basin_#5_ -32400 flow_(FlowBoundary_#3,_Basin_#5)_ +32400 flow_(Basin_#5,_Pump_#7)_ = +0
 volume_conservation_Basin_#6_: +1 basin_storage_change_Basin_#6_ -32400 flow_(FlowBoundary_#4,_Basin_#6)_ +32400 flow_(Basin_#6,_Pump_#8)_ = +0
 flow_conservation_pump_Pump_#7_: +1 flow_(Basin_#5,_Pump_#7)_ -1 flow_(Pump_#7,_Basin_#1)_ = +0
 flow_conservation_pump_Pump_#8_: +1 flow_(Basin_#6,_Pump_#8)_ -1 flow_(Pump_#8,_Basin_#1)_ = +0
 user_demand_allocated_sum_constraint_UserDemand_#2_: +1 flow_(Basin_#1,_UserDemand_#2)_ -1 user_demand_allocated_(UserDemand_#2,_priority_1)_ = +0
 user_demand_relative_error_constraint_(UserDemand_#2,_priority_1)_: +1 user_demand_allocated_(UserDemand_#2,_priority_1)_ +1 user_demand_error_first_(UserDemand_#2,_priority_1)_ >= +1
 user_demand_return_flow_UserDemand_#2_: +1 flow_(UserDemand_#2,_Basin_#1)_ = +0
 average_flow_unit_error_constraint_priority_1_: -1 user_demand_error_first_(UserDemand_#2,_priority_1)_ +1 average_flow_unit_error_priority_1_ = +0
 user_demand_fairness_error_constraint_(UserDemand_#2,_priority_1)_: -1 user_demand_error_first_(UserDemand_#2,_priority_1)_ +1 user_demand_error_second_(UserDemand_#2,_priority_1)_ +1 average_flow_unit_error_priority_1_ >= +0
 flow_change_constraint_(Pump_#7,_sign_minus_1)_: +1 flow_(Basin_#5,_Pump_#7)_ +1 flow_change_Pump_#7_ >= +0.1388888888888889
 flow_change_constraint_(Pump_#7,_sign_1)_: -1 flow_(Basin_#5,_Pump_#7)_ +1 flow_change_Pump_#7_ >= -0.1388888888888889
 flow_change_constraint_(Pump_#8,_sign_minus_1)_: +1 flow_(Basin_#6,_Pump_#8)_ +1 flow_change_Pump_#8_ >= -0
 flow_change_constraint_(Pump_#8,_sign_1)_: -1 flow_(Basin_#6,_Pump_#8)_ +1 flow_change_Pump_#8_ >= +0
bounds
 -68400 <= basin_storage_change_Basin_#5_
 -72400 <= basin_storage_change_Basin_#6_
 low_storage_factor_Basin_#1_ <= 1
 low_storage_factor_Basin_#5_ <= 1
 low_storage_factor_Basin_#6_ <= 1
 flow_(Basin_#1,_UserDemand_#2)_ <= 1
 flow_(UserDemand_#2,_Basin_#1)_ <= 1
 flow_(FlowBoundary_#3,_Basin_#5)_ = 0.59999999999999998
 flow_(Basin_#5,_Pump_#7)_ <= 2
 flow_(Pump_#7,_Basin_#1)_ <= 2
 flow_(FlowBoundary_#4,_Basin_#6)_ = 0.59999999999999998
 flow_(Basin_#6,_Pump_#8)_ <= 2
 flow_(Pump_#8,_Basin_#1)_ <= 2
 user_demand_allocated_(UserDemand_#2,_priority_1)_ <= 1
 user_demand_error_first_(UserDemand_#2,_priority_1)_ <= 1
 user_demand_error_second_(UserDemand_#2,_priority_1)_ <= 1
 average_flow_unit_error_priority_1_ <= 1
end
