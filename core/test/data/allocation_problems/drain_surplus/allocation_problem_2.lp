minimize
obj: 1 flow_change_Outlet_#2_
subject to
c1: -1 low_storage_factor_Basin_#1_ <= -1
c2: 1 level_demand_error_Basin_#1,1,lower,first_ + 1 level_demand_error_Basin_#1,1,upper,first_ <= 0.5350582147477362
c3: 1 level_demand_error_Basin_#1,1,lower,second_ + 1 level_demand_error_Basin_#1,1,upper,second_ <= 0
c4: 40 flow_(Outlet_#2,_Terminal_#3)_ <= 1.6765847347994844
flow_conservation_outlet_Outlet_#2_: 1 flow_(Basin_#1,_Outlet_#2)_ - 1 flow_(Outlet_#2,_Terminal_#3)_ = 0
volume_conservation_Basin_#1_: 1 basin_storage_change_Basin_#1_ + 1 flow_(Basin_#1,_Outlet_#2)_ = 0
storage_constraint_lower_Basin_#1,1_: 1 basin_storage_change_Basin_#1_ + 1 level_demand_error_Basin_#1,1,lower,first_ - 1 storage_slack_lower_Basin_#1,1_ = -1.2238033635187582
storage_constraint_upper_Basin_#1,1_: -1 basin_storage_change_Basin_#1_ + 1 level_demand_error_Basin_#1,1,upper,first_ - 1 storage_slack_upper_Basin_#1,1_ = 0.5769728331177233
average_storage_unit_error_constraint_1,upper_: -1 level_demand_error_Basin_#1,1,upper,first_ + 1 average_storage_unit_error_1,upper_ = 0
average_storage_unit_error_constraint_1,lower_: -1 level_demand_error_Basin_#1,1,lower,first_ + 1 average_storage_unit_error_1,lower_ = 0
level_demand_fairness_error_constraint_Basin_#1,1,lower_: -1 level_demand_error_Basin_#1,1,lower,first_ + 1 level_demand_error_Basin_#1,1,lower,second_ + 1 average_storage_unit_error_1,lower_ - 1 level_demand_fairness_error_slack_Basin_#1,1,lower_ = 0
level_demand_fairness_error_constraint_Basin_#1,1,upper_: -1 level_demand_error_Basin_#1,1,upper,first_ + 1 level_demand_error_Basin_#1,1,upper,second_ + 1 average_storage_unit_error_1,upper_ - 1 level_demand_fairness_error_slack_Basin_#1,1,upper_ = 0
flow_change_constraint_Outlet_#2,_1_: 1 flow_(Basin_#1,_Outlet_#2)_ + 1 flow_change_Outlet_#2_ - 1 flow_change_slack_Outlet_#2,_1_ = 0.04191461836998706
flow_change_constraint_Outlet_#2,1_: -1 flow_(Basin_#1,_Outlet_#2)_ + 1 flow_change_Outlet_#2_ - 1 flow_change_slack_Outlet_#2,1_ = -0.04191461836998706
Bounds
basin_storage_change_Basin_#1_ >= -1.2238033635187582
0 <= low_storage_factor_Basin_#1_ <= 1
0 <= flow_(Basin_#1,_Outlet_#2)_ <= 0.04191461836998706
0 <= flow_(Outlet_#2,_Terminal_#3)_ <= 0.04191461836998706
level_demand_error_Basin_#1,1,lower,first_ >= 0
level_demand_error_Basin_#1,1,lower,second_ >= 0
level_demand_error_Basin_#1,1,upper,first_ >= 0
level_demand_error_Basin_#1,1,upper,second_ >= 0
storage_slack_lower_Basin_#1,1_ >= 0
storage_slack_upper_Basin_#1,1_ >= 0
average_storage_unit_error_1,lower_ >= 0
average_storage_unit_error_1,upper_ >= 0
level_demand_fairness_error_slack_Basin_#1,1,lower_ >= 0
level_demand_fairness_error_slack_Basin_#1,1,upper_ >= 0
flow_change_Outlet_#2_ >= 0
flow_change_slack_Outlet_#2,_1_ >= 0
flow_change_slack_Outlet_#2,1_ >= 0
End
