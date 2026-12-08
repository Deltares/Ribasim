\ File written by HiGHS .lp file handler
min
 obj: +20 flow_(LinearResistance_#2,_Basin_#3)_ 
st
 volume_conservation_Basin_#1_: +1 basin_storage_change_Basin_#1_ +1 flow_(Basin_#1,_LinearResistance_#2)_ = +0
 volume_conservation_Basin_#3_: +1 basin_storage_change_Basin_#3_ -1 flow_(LinearResistance_#2,_Basin_#3)_ = +0
 flow_conservation_linear_resistance_LinearResistance_#2_: +1 flow_(Basin_#1,_LinearResistance_#2)_ -1 flow_(LinearResistance_#2,_Basin_#3)_ = +0
 linear_resistance_constraint_LinearResistance_#2_: -0.032400000000000005 basin_storage_change_Basin_#1_ +0.032400000000000005 basin_storage_change_Basin_#3_ +0.025920000000000002 low_storage_factor_Basin_#3_ +1 flow_(Basin_#1,_LinearResistance_#2)_ = +0
 flow_demand_allocated_sum_constraint_LinearResistance_#2_: +1 flow_(Basin_#1,_LinearResistance_#2)_ -1 flow_demand_allocated_(LinearResistance_#2,_priority_1)_ -1 flow_demand_extra_LinearResistance_#2_ = +0
 flow_demand_relative_error_constraint_(LinearResistance_#2,_priority_1)_: +1 flow_demand_allocated_(LinearResistance_#2,_priority_1)_ +0.0051840000000000002 flow_demand_error_first_(LinearResistance_#2,_priority_1)_ -1 flow_demand_relative_error_slack_(LinearResistance_#2,_priority_1)_ = +0.0051840000000000002
 average_flow_unit_error_constraint_priority_1_: -1 flow_demand_error_first_(LinearResistance_#2,_priority_1)_ +1 average_flow_unit_error_priority_1_ = +0
 flow_demand_fairness_error_constraint_(LinearResistance_#2,_priority_1)_: -1 flow_demand_error_first_(LinearResistance_#2,_priority_1)_ +1 flow_demand_error_second_(LinearResistance_#2,_priority_1)_ -1 flow_demand_fairness_error_slack_(LinearResistance_#2,_priority_1)_ +1 average_flow_unit_error_priority_1_ = +0
bounds
 -0.80000000000000004 <= basin_storage_change_Basin_#1_
 -1.6000000000000001 <= basin_storage_change_Basin_#3_
 low_storage_factor_Basin_#1_ <= 1
 low_storage_factor_Basin_#3_ <= 1
 flow_(Basin_#1,_LinearResistance_#2)_ free
 flow_(LinearResistance_#2,_Basin_#3)_ free
 -inf <= flow_demand_allocated_(LinearResistance_#2,_priority_1)_ <= 0.0051840000000000002
 flow_demand_error_first_(LinearResistance_#2,_priority_1)_ <= 1
 flow_demand_error_second_(LinearResistance_#2,_priority_1)_ <= 1
 average_flow_unit_error_priority_1_ <= 1
end
