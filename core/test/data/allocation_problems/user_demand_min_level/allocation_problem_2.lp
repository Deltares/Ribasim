\ File written by HiGHS .lp file handler
min
 obj: +1 flow_change_Pump_#6_ +1.01 flow_change_Outlet_#2_ 
st
 volume_conservation_Basin_#1_: +1 basin_storage_change_Basin_#1_ +1 flow_(Basin_#1,_Outlet_#2)_ +1 flow_(Basin_#1,_Pump_#6)_ = +0
 volume_conservation_Basin_#3_: +1 basin_storage_change_Basin_#3_ -1 flow_(Outlet_#2,_Basin_#3)_ +1 flow_(Basin_#3,_UserDemand_#4)_ = +0
 volume_conservation_Basin_#7_: +1 basin_storage_change_Basin_#7_ -1 flow_(Pump_#6,_Basin_#7)_ +1 flow_(Basin_#7,_UserDemand_#8)_ = +0
 flow_conservation_pump_Pump_#6_: +1 flow_(Basin_#1,_Pump_#6)_ -1 flow_(Pump_#6,_Basin_#7)_ = +0
 flow_conservation_outlet_Outlet_#2_: +1 flow_(Basin_#1,_Outlet_#2)_ -1 flow_(Outlet_#2,_Basin_#3)_ = +0
 user_demand_allocated_sum_constraint_UserDemand_#4_: +1 flow_(Basin_#3,_UserDemand_#4)_ -1 user_demand_allocated_(UserDemand_#4,_priority_1)_ = +0
 user_demand_allocated_sum_constraint_UserDemand_#8_: +1 flow_(Basin_#7,_UserDemand_#8)_ -1 user_demand_allocated_(UserDemand_#8,_priority_1)_ = +0
 user_demand_relative_error_constraint_(UserDemand_#4,_priority_1)_: +1 user_demand_allocated_(UserDemand_#4,_priority_1)_ +0.0055083304998299904 user_demand_error_first_(UserDemand_#4,_priority_1)_ -1 user_demand_relative_error_slack_(UserDemand_#4,_priority_1)_ = +0.0055083304998299904
 user_demand_relative_error_constraint_(UserDemand_#8,_priority_1)_: +1 user_demand_allocated_(UserDemand_#8,_priority_1)_ +0.0055083304998299904 user_demand_error_first_(UserDemand_#8,_priority_1)_ -1 user_demand_relative_error_slack_(UserDemand_#8,_priority_1)_ = +0.0055083304998299904
 user_demand_return_flow_UserDemand_#4_: +1 flow_(UserDemand_#4,_Terminal_#5)_ = +0
 user_demand_return_flow_UserDemand_#8_: +1 flow_(UserDemand_#8,_Terminal_#5)_ = +0
 average_flow_unit_error_constraint_priority_1_: -0.5 user_demand_error_first_(UserDemand_#4,_priority_1)_ -0.5 user_demand_error_first_(UserDemand_#8,_priority_1)_ +1 average_flow_unit_error_priority_1_ = +0
 user_demand_fairness_error_constraint_(UserDemand_#4,_priority_1)_: -1 user_demand_error_first_(UserDemand_#4,_priority_1)_ +1 user_demand_error_second_(UserDemand_#4,_priority_1)_ -1 user_demand_fairness_error_slack_(UserDemand_#4,_priority_1)_ +1 average_flow_unit_error_priority_1_ = +0
 user_demand_fairness_error_constraint_(UserDemand_#8,_priority_1)_: -1 user_demand_error_first_(UserDemand_#8,_priority_1)_ +1 user_demand_error_second_(UserDemand_#8,_priority_1)_ -1 user_demand_fairness_error_slack_(UserDemand_#8,_priority_1)_ +1 average_flow_unit_error_priority_1_ = +0
 flow_change_constraint_(Pump_#6,_sign_minus_1)_: +1 flow_(Basin_#1,_Pump_#6)_ +1 flow_change_Pump_#6_ -1 flow_change_slack_negative_Pump_#6_ = +0.00076504590275416537
 flow_change_constraint_(Pump_#6,_sign_1)_: -1 flow_(Basin_#1,_Pump_#6)_ +1 flow_change_Pump_#6_ -1 flow_change_slack_positive_Pump_#6_ = -0.00076504590275416537
 flow_change_constraint_(Outlet_#2,_sign_minus_1)_: +1 flow_(Basin_#1,_Outlet_#2)_ +1 flow_change_Outlet_#2_ -1 flow_change_slack_negative_Outlet_#2_ = +0.00076504590275416537
 flow_change_constraint_(Outlet_#2,_sign_1)_: -1 flow_(Basin_#1,_Outlet_#2)_ +1 flow_change_Outlet_#2_ -1 flow_change_slack_positive_Outlet_#2_ = -0.00076504590275416537
bounds
 -3.398843930635838 <= basin_storage_change_Basin_#1_
 low_storage_factor_Basin_#1_ <= 1
 low_storage_factor_Basin_#3_ <= 1
 low_storage_factor_Basin_#7_ <= 1
 flow_(Basin_#1,_Outlet_#2)_ <= 0.055083304998299901
 flow_(Outlet_#2,_Basin_#3)_ <= 0.055083304998299901
 flow_(Basin_#3,_UserDemand_#4)_ <= 0.0055083304998299904
 flow_(UserDemand_#4,_Terminal_#5)_ <= 0.0055083304998299904
 flow_(Basin_#1,_Pump_#6)_ <= 0.055083304998299901
 flow_(Pump_#6,_Basin_#7)_ <= 0.055083304998299901
 flow_(Basin_#7,_UserDemand_#8)_ <= 0.0055083304998299904
 flow_(UserDemand_#8,_Terminal_#5)_ <= 0.0055083304998299904
 user_demand_allocated_(UserDemand_#4,_priority_1)_ <= 0.0055083304998299904
 user_demand_allocated_(UserDemand_#8,_priority_1)_ <= 0.0055083304998299904
 user_demand_error_first_(UserDemand_#4,_priority_1)_ <= 1
 user_demand_error_first_(UserDemand_#8,_priority_1)_ <= 1
 user_demand_error_second_(UserDemand_#4,_priority_1)_ <= 1
 user_demand_error_second_(UserDemand_#8,_priority_1)_ <= 1
 average_flow_unit_error_priority_1_ <= 1
end
