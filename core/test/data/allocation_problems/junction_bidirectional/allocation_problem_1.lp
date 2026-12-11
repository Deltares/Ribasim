\ File written by HiGHS .lp file handler
min
 obj: +50 flow_(Pump_#5,_Terminal_#6)_ +50 flow_(Pump_#8,_Terminal_#6)_ +20 flow_(LinearResistance_#10,_Basin_#1)_ 
st
 volume_conservation_Basin_#1_: +1 basin_storage_change_Basin_#1_ -32400 flow_(FlowBoundary_#4,_Basin_#1)_ -32400 flow_(FlowBoundary_#7,_Basin_#1)_ -32400 flow_(LinearResistance_#10,_Basin_#1)_ -32400 flow_(UserDemand_#9,_Basin_#1)_ +32400 flow_(Basin_#1,_Pump_#5)_ +32400 flow_(Basin_#1,_Pump_#8)_ +32400 flow_(Basin_#1,_UserDemand_#9)_ = +0
 volume_conservation_Basin_#11_: +1 basin_storage_change_Basin_#11_ +32400 flow_(Basin_#11,_LinearResistance_#10)_ = +0
 flow_conservation_pump_Pump_#5_: -1 flow_(Pump_#5,_Terminal_#6)_ +1 flow_(Basin_#1,_Pump_#5)_ = +0
 flow_conservation_pump_Pump_#8_: -1 flow_(Pump_#8,_Terminal_#6)_ +1 flow_(Basin_#1,_Pump_#8)_ = +0
 flow_conservation_linear_resistance_LinearResistance_#10_: +1 flow_(Basin_#11,_LinearResistance_#10)_ -1 flow_(LinearResistance_#10,_Basin_#1)_ = +0
 linear_resistance_constraint_LinearResistance_#10_: +1e-10 basin_storage_change_Basin_#1_ -1.0000000000000001e-09 basin_storage_change_Basin_#11_ +3.9999784008838402e-05 low_storage_factor_Basin_#1_ +1 flow_(Basin_#11,_LinearResistance_#10)_ = +0
 pump_constraint_Pump_#5_: -0.00029999999999999997 low_storage_factor_Basin_#1_ +1 flow_(Basin_#1,_Pump_#5)_ = +0
 pump_constraint_Pump_#8_: -0.00069999999999999999 low_storage_factor_Basin_#1_ +1 flow_(Basin_#1,_Pump_#8)_ = +0
 user_demand_allocated_sum_constraint_UserDemand_#9_: +1 flow_(Basin_#1,_UserDemand_#9)_ -1 user_demand_allocated_(UserDemand_#9,_priority_1)_ = +0
 user_demand_relative_error_constraint_(UserDemand_#9,_priority_1)_: +1 user_demand_allocated_(UserDemand_#9,_priority_1)_ +0.00020000000000000001 user_demand_error_first_(UserDemand_#9,_priority_1)_ >= +0.00020000000000000001
 user_demand_return_flow_UserDemand_#9_: +1 flow_(UserDemand_#9,_Basin_#1)_ -0.5 flow_(Basin_#1,_UserDemand_#9)_ = +0
 average_flow_unit_error_constraint_priority_1_: -1 user_demand_error_first_(UserDemand_#9,_priority_1)_ +1 average_flow_unit_error_priority_1_ = +0
 user_demand_fairness_error_constraint_(UserDemand_#9,_priority_1)_: -1 user_demand_error_first_(UserDemand_#9,_priority_1)_ +1 user_demand_error_second_(UserDemand_#9,_priority_1)_ +1 average_flow_unit_error_priority_1_ >= +0
bounds
 -500019.44000803493 <= basin_storage_change_Basin_#1_
 -10002.159991965087 <= basin_storage_change_Basin_#11_
 low_storage_factor_Basin_#1_ <= 1
 low_storage_factor_Basin_#11_ <= 1
 flow_(Pump_#5,_Terminal_#6)_ free
 flow_(Pump_#8,_Terminal_#6)_ free
 flow_(Basin_#11,_LinearResistance_#10)_ free
 flow_(FlowBoundary_#4,_Basin_#1)_ = 0.001
 flow_(FlowBoundary_#7,_Basin_#1)_ = 0.00050000000000000001
 flow_(LinearResistance_#10,_Basin_#1)_ free
 flow_(UserDemand_#9,_Basin_#1)_ <= 0.00020000000000000001
 flow_(Basin_#1,_Pump_#5)_ free
 flow_(Basin_#1,_Pump_#8)_ free
 flow_(Basin_#1,_UserDemand_#9)_ <= 0.00020000000000000001
 user_demand_allocated_(UserDemand_#9,_priority_1)_ <= 0.00020000000000000001
 user_demand_error_first_(UserDemand_#9,_priority_1)_ <= 1
 user_demand_error_second_(UserDemand_#9,_priority_1)_ <= 1
 average_flow_unit_error_priority_1_ <= 1
 flow_change_Pump_#5_ = 0
 flow_change_Pump_#8_ = 0
end
