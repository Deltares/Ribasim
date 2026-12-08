\ File written by HiGHS .lp file handler
min
 obj: +1 flow_change_Outlet_#2_ 
st
 volume_conservation_Basin_#3_: +1 basin_storage_change_Basin_#3_ -1 flow_(Outlet_#2,_Basin_#3)_ +1 flow_(Basin_#3,_UserDemand_#4)_ -1 flow_(UserDemand_#4,_Basin_#3)_ = +0
 flow_conservation_outlet_Outlet_#2_: +1 flow_(LevelBoundary_#1,_Outlet_#2)_ -1 flow_(Outlet_#2,_Basin_#3)_ = +0
 user_demand_allocated_sum_constraint_UserDemand_#4_: +1 flow_(Basin_#3,_UserDemand_#4)_ -1 user_demand_allocated_(UserDemand_#4,_priority_1)_ = +0
 user_demand_relative_error_constraint_(UserDemand_#4,_priority_1)_: +1 user_demand_allocated_(UserDemand_#4,_priority_1)_ -1 user_demand_relative_error_slack_(UserDemand_#4,_priority_1)_ = +0
 user_demand_return_flow_UserDemand_#4_: +1 flow_(UserDemand_#4,_Basin_#3)_ = +0
 average_flow_unit_error_constraint_priority_1_: +1 average_flow_unit_error_priority_1_ = +0
 user_demand_fairness_error_constraint_(UserDemand_#4,_priority_1)_: -1 user_demand_error_first_(UserDemand_#4,_priority_1)_ +1 user_demand_error_second_(UserDemand_#4,_priority_1)_ -1 user_demand_fairness_error_slack_(UserDemand_#4,_priority_1)_ +1 average_flow_unit_error_priority_1_ = +0
 flow_change_constraint_(Outlet_#2,_sign_minus_1)_: +1 flow_(LevelBoundary_#1,_Outlet_#2)_ +1 flow_change_Outlet_#2_ -1 flow_change_slack_negative_Outlet_#2_ = +0
 flow_change_constraint_(Outlet_#2,_sign_1)_: -1 flow_(LevelBoundary_#1,_Outlet_#2)_ +1 flow_change_Outlet_#2_ -1 flow_change_slack_positive_Outlet_#2_ = -0
bounds
 -0.039215686274509803 <= basin_storage_change_Basin_#3_
 low_storage_factor_Basin_#3_ <= 1
 flow_(LevelBoundary_#1,_Outlet_#2)_ <= 114.35294117647058
 flow_(Outlet_#2,_Basin_#3)_ <= 114.35294117647058
 flow_(Basin_#3,_UserDemand_#4)_ = 0
 flow_(UserDemand_#4,_Basin_#3)_ = 0
 user_demand_allocated_(UserDemand_#4,_priority_1)_ = 0
 user_demand_error_first_(UserDemand_#4,_priority_1)_ <= 1
 user_demand_error_second_(UserDemand_#4,_priority_1)_ <= 1
 average_flow_unit_error_priority_1_ <= 1
end
