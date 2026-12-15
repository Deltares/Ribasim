\ File written by HiGHS .lp file handler
min
 obj: +50 flow_(Pump_#2,_Junction_#4)_ 
st
 volume_conservation_Basin_#1_: +1 basin_storage_change_Basin_#1_ +32400 flow_(Basin_#1,_Pump_#2)_ = +0
 volume_conservation_Basin_#8_: +1 basin_storage_change_Basin_#8_ -32400 flow_(Junction_#4,_Basin_#8)_ = +0
 volume_conservation_Basin_#9_: +1 basin_storage_change_Basin_#9_ -32400 flow_(Junction_#4,_Basin_#9)_ = +0
 volume_conservation_Basin_#11_: +1 basin_storage_change_Basin_#11_ -32400 flow_(Junction_#10,_Basin_#11)_ = +0
 flow_conservation_junction_pump_(Pump_#2,_Junction_#4)_: -1 flow_(Basin_#1,_Pump_#2)_ +1 flow_(Pump_#2,_Junction_#4)_ = +0
 pump_constraint_Pump_#2_: -0.002 low_storage_factor_Basin_#1_ +1 flow_(Basin_#1,_Pump_#2)_ = +0
 junction_outflow_(Junction_#4,_Basin_#8)_: -0.69999999999999996 flow_(Pump_#2,_Junction_#4)_ -0.69999999999999996 flow_(FlowBoundary_#3,_Junction_#4)_ +0.69999999999999996 flow_(Junction_#4,_UserDemand_#5)_ +1 flow_(Junction_#4,_Basin_#8)_ = +0
 junction_outflow_(Junction_#4,_Basin_#9)_: -0.30000000000000004 flow_(Pump_#2,_Junction_#4)_ -0.30000000000000004 flow_(FlowBoundary_#3,_Junction_#4)_ +0.30000000000000004 flow_(Junction_#4,_UserDemand_#5)_ +1 flow_(Junction_#4,_Basin_#9)_ = +0
 junction_outflow_(Junction_#10,_Basin_#11)_: -1 flow_(UserDemand_#5,_Junction_#10)_ +1 flow_(Junction_#10,_Basin_#11)_ = +0
 user_demand_allocated_sum_constraint_UserDemand_#5_: +1 flow_(Junction_#4,_UserDemand_#5)_ -1 user_demand_allocated_(UserDemand_#5,_priority_1)_ = +0
 user_demand_relative_error_constraint_(UserDemand_#5,_priority_1)_: +1 user_demand_allocated_(UserDemand_#5,_priority_1)_ +0.0040000000000000001 user_demand_error_first_(UserDemand_#5,_priority_1)_ >= +0.0040000000000000001
 user_demand_return_flow_junction_(UserDemand_#5,_Junction_#10)_: -0.5 flow_(Junction_#4,_UserDemand_#5)_ +1 flow_(UserDemand_#5,_Junction_#10)_ = +0
 average_flow_unit_error_constraint_priority_1_: -1 user_demand_error_first_(UserDemand_#5,_priority_1)_ +1 average_flow_unit_error_priority_1_ = +0
 user_demand_fairness_error_constraint_(UserDemand_#5,_priority_1)_: -1 user_demand_error_first_(UserDemand_#5,_priority_1)_ +1 user_demand_error_second_(UserDemand_#5,_priority_1)_ +1 average_flow_unit_error_priority_1_ >= +0
bounds
 -999892 <= basin_storage_change_Basin_#1_
 -100037.8 <= basin_storage_change_Basin_#8_
 -100016.20000000001 <= basin_storage_change_Basin_#9_
 -100108 <= basin_storage_change_Basin_#11_
 low_storage_factor_Basin_#1_ <= 1
 low_storage_factor_Basin_#8_ <= 1
 low_storage_factor_Basin_#9_ <= 1
 low_storage_factor_Basin_#11_ <= 1
 flow_(Basin_#1,_Pump_#2)_ free
 flow_(FlowBoundary_#3,_Junction_#4)_ = 0.0030000000000000001
 flow_(Junction_#4,_UserDemand_#5)_ <= 0.0040000000000000001
 flow_(UserDemand_#5,_Junction_#10)_ <= 0.0040000000000000001
 user_demand_allocated_(UserDemand_#5,_priority_1)_ <= 0.0040000000000000001
 user_demand_error_first_(UserDemand_#5,_priority_1)_ <= 1
 user_demand_error_second_(UserDemand_#5,_priority_1)_ <= 1
 average_flow_unit_error_priority_1_ <= 1
 flow_change_Pump_#2_ = 0
end
