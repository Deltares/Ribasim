\ File written by HiGHS .lp file handler
min
 obj: +1 flow_change_Pump_#7_ +1.0024999999999999 flow_change_Outlet_#5_ +1.0049999999999999 flow_change_Outlet_#10_ +1.0075000000000001 flow_change_Outlet_#12_ +1.01 flow_change_Outlet_#13_ 
st
 volume_conservation_Basin_#3_: +1 basin_storage_change_Basin_#3_ +1 flow_(Basin_#3,_Outlet_#5)_ +1 flow_(Basin_#3,_ManningResistance_#2)_ -1 flow_(Outlet_#12,_Basin_#3)_ = +0.0050427525316358883
 volume_conservation_Basin_#4_: +1 basin_storage_change_Basin_#4_ -1 flow_(Outlet_#5,_Basin_#4)_ +1 flow_(Basin_#4,_Outlet_#13)_ = +0.0050427525316358883
 volume_conservation_Basin_#6_: +1 basin_storage_change_Basin_#6_ -1 flow_(Outlet_#13,_Basin_#6)_ +1 flow_(Basin_#6,_Pump_#7)_ = +0.0050427525316358883
 volume_conservation_Basin_#9_: +1 basin_storage_change_Basin_#9_ -1 flow_(ManningResistance_#2,_Basin_#9)_ -1 flow_(Pump_#7,_Basin_#9)_ +1 flow_(Basin_#9,_Outlet_#10)_ = +0.0050427525316358883
 flow_conservation_pump_Pump_#7_: +1 flow_(Basin_#6,_Pump_#7)_ -1 flow_(Pump_#7,_Basin_#9)_ = +0
 flow_conservation_outlet_Outlet_#5_: +1 flow_(Basin_#3,_Outlet_#5)_ -1 flow_(Outlet_#5,_Basin_#4)_ = +0
 flow_conservation_outlet_Outlet_#10_: +1 flow_(Basin_#9,_Outlet_#10)_ -1 flow_(Outlet_#10,_LevelBoundary_#17)_ = +0
 flow_conservation_outlet_Outlet_#12_: +1 flow_(LevelBoundary_#11,_Outlet_#12)_ -1 flow_(Outlet_#12,_Basin_#3)_ = +0
 flow_conservation_outlet_Outlet_#13_: +1 flow_(Basin_#4,_Outlet_#13)_ -1 flow_(Outlet_#13,_Basin_#6)_ = +0
 flow_conservation_manning_resistance_ManningResistance_#2_: -1 flow_(ManningResistance_#2,_Basin_#9)_ +1 flow_(Basin_#3,_ManningResistance_#2)_ = +0
 manning_resistance_constraint_ManningResistance_#2_: -513.32326586244392 basin_storage_change_Basin_#3_ +513.32831133460559 basin_storage_change_Basin_#9_ +0.0035814269990316339 low_storage_factor_Basin_#9_ +1 flow_(Basin_#3,_ManningResistance_#2)_ = +0
 flow_demand_allocated_sum_constraint_Pump_#7_: +1 flow_(Basin_#6,_Pump_#7)_ -1 flow_demand_allocated_(Pump_#7,_priority_2)_ -1 flow_demand_extra_Pump_#7_ = +0
 flow_demand_relative_error_constraint_(Pump_#7,_priority_2)_: +1 flow_demand_allocated_(Pump_#7,_priority_2)_ -1 flow_demand_relative_error_slack_(Pump_#7,_priority_2)_ = +0
 storage_constraint_lower_(Basin_#3,_priority_3)_: +1 basin_storage_change_Basin_#3_ +1 level_demand_error_lower_first_(Basin_#3,_priority_3)_ -1 storage_slack_lower_(Basin_#3,_priority_3)_ = -0.015564051023567557
 storage_constraint_lower_(Basin_#4,_priority_1)_: +1 basin_storage_change_Basin_#4_ +1 level_demand_error_lower_first_(Basin_#4,_priority_1)_ -1 storage_slack_lower_(Basin_#4,_priority_1)_ = +0
 storage_constraint_lower_(Basin_#6,_priority_1)_: +1 basin_storage_change_Basin_#6_ +1 level_demand_error_lower_first_(Basin_#6,_priority_1)_ -1 storage_slack_lower_(Basin_#6,_priority_1)_ = +0
 storage_constraint_upper_(Basin_#3,_priority_3)_: -1 basin_storage_change_Basin_#3_ +1 level_demand_error_upper_first_(Basin_#3,_priority_3)_ -1 storage_slack_upper_(Basin_#3,_priority_3)_ = +0
 storage_constraint_upper_(Basin_#4,_priority_1)_: -1 basin_storage_change_Basin_#4_ +1 level_demand_error_upper_first_(Basin_#4,_priority_1)_ -1 storage_slack_upper_(Basin_#4,_priority_1)_ = +0
 storage_constraint_upper_(Basin_#6,_priority_1)_: -1 basin_storage_change_Basin_#6_ +1 level_demand_error_upper_first_(Basin_#6,_priority_1)_ -1 storage_slack_upper_(Basin_#6,_priority_1)_ = +0
 average_flow_unit_error_constraint_priority_2_: +1 average_flow_unit_error_priority_2_ = +0
 flow_demand_fairness_error_constraint_(Pump_#7,_priority_2)_: -1 flow_demand_error_first_(Pump_#7,_priority_2)_ +1 flow_demand_error_second_(Pump_#7,_priority_2)_ -1 flow_demand_fairness_error_slack_(Pump_#7,_priority_2)_ +1 average_flow_unit_error_priority_2_ = +0
 average_storage_unit_error_constraint_(priority_1,_lower)_: -1 level_demand_error_lower_first_(Basin_#4,_priority_1)_ -1 level_demand_error_lower_first_(Basin_#6,_priority_1)_ +2 average_storage_unit_error_lower_priority_1_ = +0
 average_storage_unit_error_constraint_(priority_3,_lower)_: -1 level_demand_error_lower_first_(Basin_#3,_priority_3)_ +1 average_storage_unit_error_lower_priority_3_ = +0
 average_storage_unit_error_constraint_(priority_1,_upper)_: -1 level_demand_error_upper_first_(Basin_#4,_priority_1)_ -1 level_demand_error_upper_first_(Basin_#6,_priority_1)_ +2 average_storage_unit_error_upper_priority_1_ = +0
 average_storage_unit_error_constraint_(priority_3,_upper)_: -1 level_demand_error_upper_first_(Basin_#3,_priority_3)_ +1 average_storage_unit_error_upper_priority_3_ = +0
 level_demand_fairness_error_constraint_(Basin_#3,_priority_3,_lower)_: -1 level_demand_error_lower_first_(Basin_#3,_priority_3)_ +1 level_demand_error_lower_second_(Basin_#3,_priority_3)_ -1 level_demand_fairness_error_slack_lower_(Basin_#3,_priority_3)_ +1 average_storage_unit_error_lower_priority_3_ = +0
 level_demand_fairness_error_constraint_(Basin_#4,_priority_1,_lower)_: -0.99545454550000001 level_demand_error_lower_first_(Basin_#4,_priority_1)_ +1 level_demand_error_lower_second_(Basin_#4,_priority_1)_ -1 level_demand_fairness_error_slack_lower_(Basin_#4,_priority_1)_ +1 average_storage_unit_error_lower_priority_1_ = +0
 level_demand_fairness_error_constraint_(Basin_#6,_priority_1,_lower)_: -1.0045871559170103 level_demand_error_lower_first_(Basin_#6,_priority_1)_ +1 level_demand_error_lower_second_(Basin_#6,_priority_1)_ -1 level_demand_fairness_error_slack_lower_(Basin_#6,_priority_1)_ +1 average_storage_unit_error_lower_priority_1_ = +0
 level_demand_fairness_error_constraint_(Basin_#3,_priority_3,_upper)_: -1 level_demand_error_upper_first_(Basin_#3,_priority_3)_ +1 level_demand_error_upper_second_(Basin_#3,_priority_3)_ -1 level_demand_fairness_error_slack_upper_(Basin_#3,_priority_3)_ +1 average_storage_unit_error_upper_priority_3_ = +0
 level_demand_fairness_error_constraint_(Basin_#4,_priority_1,_upper)_: -0.99545454550000001 level_demand_error_upper_first_(Basin_#4,_priority_1)_ +1 level_demand_error_upper_second_(Basin_#4,_priority_1)_ -1 level_demand_fairness_error_slack_upper_(Basin_#4,_priority_1)_ +1 average_storage_unit_error_upper_priority_1_ = +0
 level_demand_fairness_error_constraint_(Basin_#6,_priority_1,_upper)_: -1.0045871559170103 level_demand_error_upper_first_(Basin_#6,_priority_1)_ +1 level_demand_error_upper_second_(Basin_#6,_priority_1)_ -1 level_demand_fairness_error_slack_upper_(Basin_#6,_priority_1)_ +1 average_storage_unit_error_upper_priority_1_ = +0
 flow_change_constraint_(Pump_#7,_sign_minus_1)_: +1 flow_(Basin_#6,_Pump_#7)_ +1 flow_change_Pump_#7_ -1 flow_change_slack_negative_Pump_#7_ = +0.010085505063271777
 flow_change_constraint_(Pump_#7,_sign_1)_: -1 flow_(Basin_#6,_Pump_#7)_ +1 flow_change_Pump_#7_ -1 flow_change_slack_positive_Pump_#7_ = -0.010085505063271777
 flow_change_constraint_(Outlet_#5,_sign_minus_1)_: +1 flow_(Basin_#3,_Outlet_#5)_ +1 flow_change_Outlet_#5_ -1 flow_change_slack_negative_Outlet_#5_ = +0
 flow_change_constraint_(Outlet_#5,_sign_1)_: -1 flow_(Basin_#3,_Outlet_#5)_ +1 flow_change_Outlet_#5_ -1 flow_change_slack_positive_Outlet_#5_ = -0
 flow_change_constraint_(Outlet_#10,_sign_minus_1)_: +1 flow_(Basin_#9,_Outlet_#10)_ +1 flow_change_Outlet_#10_ -1 flow_change_slack_negative_Outlet_#10_ = +0.0028732691366891183
 flow_change_constraint_(Outlet_#10,_sign_1)_: -1 flow_(Basin_#9,_Outlet_#10)_ +1 flow_change_Outlet_#10_ -1 flow_change_slack_positive_Outlet_#10_ = -0.0028732691366891183
 flow_change_constraint_(Outlet_#12,_sign_minus_1)_: +1 flow_(LevelBoundary_#11,_Outlet_#12)_ +1 flow_change_Outlet_#12_ -1 flow_change_slack_negative_Outlet_#12_ = +0
 flow_change_constraint_(Outlet_#12,_sign_1)_: -1 flow_(LevelBoundary_#11,_Outlet_#12)_ +1 flow_change_Outlet_#12_ -1 flow_change_slack_positive_Outlet_#12_ = -0
 flow_change_constraint_(Outlet_#13,_sign_minus_1)_: +1 flow_(Basin_#4,_Outlet_#13)_ +1 flow_change_Outlet_#13_ -1 flow_change_slack_negative_Outlet_#13_ = +0.0050427525316358883
 flow_change_constraint_(Outlet_#13,_sign_1)_: -1 flow_(Basin_#4,_Outlet_#13)_ +1 flow_change_Outlet_#13_ -1 flow_change_slack_positive_Outlet_#13_ = -0.0050427525316358883
bounds
 -0.89493294241536259 <= basin_storage_change_Basin_#3_
 -0.85602281485644371 <= basin_storage_change_Basin_#4_
 -0.84052950951863958 <= basin_storage_change_Basin_#6_
 -0.89493991925450656 <= basin_storage_change_Basin_#9_
 low_storage_factor_Basin_#3_ <= 1
 low_storage_factor_Basin_#4_ <= 1
 low_storage_factor_Basin_#6_ <= 1
 low_storage_factor_Basin_#9_ <= 1
 flow_(ManningResistance_#2,_Basin_#9)_ free
 flow_(Basin_#3,_Outlet_#5)_ <= 0.025213762658179442
 flow_(Basin_#3,_ManningResistance_#2)_ free
 flow_(Outlet_#5,_Basin_#4)_ <= 0.025213762658179442
 flow_(Basin_#4,_Outlet_#13)_ <= 0.025213762658179442
 flow_(Outlet_#13,_Basin_#6)_ <= 0.025213762658179442
 flow_(Basin_#6,_Pump_#7)_ <= 0.10085505063271777
 flow_(Pump_#7,_Basin_#9)_ <= 0.10085505063271777
 flow_(Basin_#9,_Outlet_#10)_ <= 0.050427525316358884
 flow_(LevelBoundary_#11,_Outlet_#12)_ <= 0.050427525316358884
 flow_(Outlet_#12,_Basin_#3)_ <= 0.050427525316358884
 flow_(Outlet_#10,_LevelBoundary_#17)_ <= 0.050427525316358884
 flow_demand_allocated_(Pump_#7,_priority_2)_ = 0
 flow_demand_extra_Pump_#7_ <= 0.10085505063271777
 flow_demand_error_first_(Pump_#7,_priority_2)_ <= 1
 flow_demand_error_second_(Pump_#7,_priority_2)_ <= 1
 average_flow_unit_error_priority_2_ <= 1
end
