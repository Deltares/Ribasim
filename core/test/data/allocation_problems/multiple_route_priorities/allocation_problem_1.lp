\ File written by HiGHS .lp file handler
min
 obj: +1 flow_change_Pump_#4_ +1.0049999999999999 flow_change_Pump_#5_ +1.01 flow_change_Pump_#6_ 
st
 volume_conservation_Basin_#2_: +1 basin_storage_change_Basin_#2_ -1 flow_(Pump_#4,_Basin_#2)_ -1 flow_(Pump_#5,_Basin_#2)_ -1 flow_(Pump_#6,_Basin_#2)_ +1 flow_(Basin_#2,_UserDemand_#1)_ -1 flow_(UserDemand_#1,_Basin_#2)_ = +0
 flow_conservation_pump_Pump_#4_: -1 flow_(Pump_#4,_Basin_#2)_ +1 flow_(LevelBoundary_#7,_Pump_#4)_ = +0
 flow_conservation_pump_Pump_#5_: -1 flow_(Pump_#5,_Basin_#2)_ +1 flow_(LevelBoundary_#8,_Pump_#5)_ = +0
 flow_conservation_pump_Pump_#6_: -1 flow_(Pump_#6,_Basin_#2)_ +1 flow_(LevelBoundary_#9,_Pump_#6)_ = +0
 user_demand_allocated_sum_constraint_UserDemand_#1_: +1 flow_(Basin_#2,_UserDemand_#1)_ -1 user_demand_allocated_(UserDemand_#1,_priority_2)_ = +0
 user_demand_relative_error_constraint_(UserDemand_#1,_priority_2)_: +1 user_demand_allocated_(UserDemand_#1,_priority_2)_ -1 user_demand_relative_error_slack_(UserDemand_#1,_priority_2)_ = +0
 user_demand_return_flow_UserDemand_#1_: +1 flow_(UserDemand_#1,_Basin_#2)_ = +0
 storage_constraint_lower_(Basin_#2,_priority_1)_: +1 basin_storage_change_Basin_#2_ +1 level_demand_error_lower_first_(Basin_#2,_priority_1)_ -1 storage_slack_lower_(Basin_#2,_priority_1)_ = +0
 storage_constraint_upper_(Basin_#2,_priority_1)_: -1 basin_storage_change_Basin_#2_ +1 level_demand_error_upper_first_(Basin_#2,_priority_1)_ -1 storage_slack_upper_(Basin_#2,_priority_1)_ = +0
 average_flow_unit_error_constraint_priority_2_: +1 average_flow_unit_error_priority_2_ = +0
 user_demand_fairness_error_constraint_(UserDemand_#1,_priority_2)_: -1 user_demand_error_first_(UserDemand_#1,_priority_2)_ +1 user_demand_error_second_(UserDemand_#1,_priority_2)_ -1 user_demand_fairness_error_slack_(UserDemand_#1,_priority_2)_ +1 average_flow_unit_error_priority_2_ = +0
 average_storage_unit_error_constraint_(priority_1,_lower)_: -1 level_demand_error_lower_first_(Basin_#2,_priority_1)_ +1 average_storage_unit_error_lower_priority_1_ = +0
 average_storage_unit_error_constraint_(priority_1,_upper)_: -1 level_demand_error_upper_first_(Basin_#2,_priority_1)_ +1 average_storage_unit_error_upper_priority_1_ = +0
 level_demand_fairness_error_constraint_(Basin_#2,_priority_1,_lower)_: -1 level_demand_error_lower_first_(Basin_#2,_priority_1)_ +1 level_demand_error_lower_second_(Basin_#2,_priority_1)_ -1 level_demand_fairness_error_slack_lower_(Basin_#2,_priority_1)_ +1 average_storage_unit_error_lower_priority_1_ = +0
 level_demand_fairness_error_constraint_(Basin_#2,_priority_1,_upper)_: -1 level_demand_error_upper_first_(Basin_#2,_priority_1)_ +1 level_demand_error_upper_second_(Basin_#2,_priority_1)_ -1 level_demand_fairness_error_slack_upper_(Basin_#2,_priority_1)_ +1 average_storage_unit_error_upper_priority_1_ = +0
 flow_change_constraint_(Pump_#4,_sign_minus_1)_: +1 flow_(LevelBoundary_#7,_Pump_#4)_ +1 flow_change_Pump_#4_ -1 flow_change_slack_negative_Pump_#4_ = +0
 flow_change_constraint_(Pump_#4,_sign_1)_: -1 flow_(LevelBoundary_#7,_Pump_#4)_ +1 flow_change_Pump_#4_ -1 flow_change_slack_positive_Pump_#4_ = -0
 flow_change_constraint_(Pump_#5,_sign_minus_1)_: +1 flow_(LevelBoundary_#8,_Pump_#5)_ +1 flow_change_Pump_#5_ -1 flow_change_slack_negative_Pump_#5_ = +0
 flow_change_constraint_(Pump_#5,_sign_1)_: -1 flow_(LevelBoundary_#8,_Pump_#5)_ +1 flow_change_Pump_#5_ -1 flow_change_slack_positive_Pump_#5_ = -0
 flow_change_constraint_(Pump_#6,_sign_minus_1)_: +1 flow_(LevelBoundary_#9,_Pump_#6)_ +1 flow_change_Pump_#6_ -1 flow_change_slack_negative_Pump_#6_ = +0
 flow_change_constraint_(Pump_#6,_sign_1)_: -1 flow_(LevelBoundary_#9,_Pump_#6)_ +1 flow_change_Pump_#6_ -1 flow_change_slack_positive_Pump_#6_ = -0
bounds
 -0.5714285714285714 <= basin_storage_change_Basin_#2_
 low_storage_factor_Basin_#2_ <= 1
 flow_(Pump_#4,_Basin_#2)_ <= 9.257142857142858
 flow_(LevelBoundary_#7,_Pump_#4)_ <= 9.257142857142858
 flow_(Pump_#5,_Basin_#2)_ <= 9.257142857142858
 flow_(LevelBoundary_#8,_Pump_#5)_ <= 9.257142857142858
 flow_(Pump_#6,_Basin_#2)_ <= 9.257142857142858
 flow_(LevelBoundary_#9,_Pump_#6)_ <= 9.257142857142858
 flow_(Basin_#2,_UserDemand_#1)_ = 0
 flow_(UserDemand_#1,_Basin_#2)_ = 0
 user_demand_allocated_(UserDemand_#1,_priority_2)_ = 0
 user_demand_error_first_(UserDemand_#1,_priority_2)_ <= 1
 user_demand_error_second_(UserDemand_#1,_priority_2)_ <= 1
 average_flow_unit_error_priority_2_ <= 1
end
