\ File written by HiGHS .lp file handler
min
 obj: +1 flow_change_Pump_#2_ 
st
 volume_conservation_Basin_#1_: +1 basin_storage_change_Basin_#1_ -1 flow_(FlowBoundary_#4,_Basin_#1)_ +1 flow_(Basin_#1,_Pump_#2)_ = +0
 flow_conservation_pump_Pump_#2_: +1 flow_(Basin_#1,_Pump_#2)_ -1 flow_(Pump_#2,_Terminal_#3)_ = +0
 flow_demand_allocated_sum_constraint_Pump_#2_: +1 flow_(Basin_#1,_Pump_#2)_ -1 flow_demand_allocated_(Pump_#2,_priority_1)_ -1 flow_demand_extra_Pump_#2_ = +0
 flow_demand_relative_error_constraint_(Pump_#2,_priority_1)_: +1 flow_demand_allocated_(Pump_#2,_priority_1)_ +0.015878461161480031 flow_demand_error_first_(Pump_#2,_priority_1)_ -1 flow_demand_relative_error_slack_(Pump_#2,_priority_1)_ = +0.015878461161480031
 average_flow_unit_error_constraint_priority_1_: -1 flow_demand_error_first_(Pump_#2,_priority_1)_ +1 average_flow_unit_error_priority_1_ = +0
 flow_demand_fairness_error_constraint_(Pump_#2,_priority_1)_: -1 flow_demand_error_first_(Pump_#2,_priority_1)_ +1 flow_demand_error_second_(Pump_#2,_priority_1)_ -1 flow_demand_fairness_error_slack_(Pump_#2,_priority_1)_ +1 average_flow_unit_error_priority_1_ = +0
 flow_change_constraint_(Pump_#2,_sign_minus_1)_: +1 flow_(Basin_#1,_Pump_#2)_ +1 flow_change_Pump_#2_ -1 flow_change_slack_negative_Pump_#2_ = +0.015878461161480031
 flow_change_constraint_(Pump_#2,_sign_1)_: -1 flow_(Basin_#1,_Pump_#2)_ +1 flow_change_Pump_#2_ -1 flow_change_slack_positive_Pump_#2_ = -0.015878461161480031
bounds
 -0.77481009556481251 <= basin_storage_change_Basin_#1_
 low_storage_factor_Basin_#1_ <= 1
 flow_(FlowBoundary_#4,_Basin_#1)_ = 0.039696152903700078
 flow_(Basin_#1,_Pump_#2)_ <= 0.079392305807400157
 flow_(Pump_#2,_Terminal_#3)_ <= 0.079392305807400157
 flow_demand_allocated_(Pump_#2,_priority_1)_ <= 0.015878461161480031
 flow_demand_extra_Pump_#2_ <= 0.079392305807400157
 flow_demand_error_first_(Pump_#2,_priority_1)_ <= 1
 flow_demand_error_second_(Pump_#2,_priority_1)_ <= 1
 average_flow_unit_error_priority_1_ <= 1
end
