minimize
obj: 1 flow_change_Outlet_#4_
subject to
c1: -1 low_storage_factor_Basin_#2_ - 1 low_storage_factor_Basin_#5_ <= -2
c2: 1 level_demand_error_Basin_#5,1,lower,first_ + 1 level_demand_error_Basin_#5,1,upper,first_ <= 0
c3: 1 level_demand_error_Basin_#5,1,lower,second_ + 1 level_demand_error_Basin_#5,1,upper,second_ <= 0
c4: 0.5 user_demand_error_UserDemand_#3,2,first_ + 0.5 user_demand_error_UserDemand_#6,2,first_ <= 0
c5: 1 user_demand_error_UserDemand_#3,2,second_ + 1 user_demand_error_UserDemand_#6,2,second_ <= 0
c6: 40 flow_(Outlet_#4,_Basin_#5)_ <= 0
flow_conservation_outlet_Outlet_#4_: 1 flow_(Basin_#2,_Outlet_#4)_ - 1 flow_(Outlet_#4,_Basin_#5)_ = 0
volume_conservation_Basin_#2_: 1 basin_storage_change_Basin_#2_ + 1 flow_(Basin_#2,_UserDemand_#3)_ + 1 flow_(Basin_#2,_Outlet_#4)_ - 1 flow_(UserDemand_#3,_Basin_#2)_ = 0
volume_conservation_Basin_#5_: 1 basin_storage_change_Basin_#5_ - 1 flow_(Outlet_#4,_Basin_#5)_ + 1 flow_(Basin_#5,_UserDemand_#6)_ - 1 flow_(UserDemand_#6,_Basin_#5)_ = 0
user_demand_allocated_sum_constraint_UserDemand_#3_: 1 flow_(Basin_#2,_UserDemand_#3)_ - 1 user_demand_allocated_UserDemand_#3,2_ = 0
user_demand_allocated_sum_constraint_UserDemand_#6_: 1 flow_(Basin_#5,_UserDemand_#6)_ - 1 user_demand_allocated_UserDemand_#6,2_ = 0
user_demand_relative_error_constraint_UserDemand_#3,2_: 1 user_demand_allocated_UserDemand_#3,2_ + 0.17704918032786887 user_demand_error_UserDemand_#3,2,first_ - 1 user_demand_relative_error_slack_UserDemand_#3,2_ = 0.17704918032786887
user_demand_relative_error_constraint_UserDemand_#6,2_: 1 user_demand_allocated_UserDemand_#6,2_ + 0.17704918032786887 user_demand_error_UserDemand_#6,2,first_ - 1 user_demand_relative_error_slack_UserDemand_#6,2_ = 0.17704918032786887
user_demand_return_flow_UserDemand_#3_: 1 flow_(UserDemand_#3,_Basin_#2)_ = 0
user_demand_return_flow_UserDemand_#6_: 1 flow_(UserDemand_#6,_Basin_#5)_ = 0
storage_constraint_lower_Basin_#5,1_: 1 basin_storage_change_Basin_#5_ + 1 level_demand_error_Basin_#5,1,lower,first_ - 1 storage_slack_lower_Basin_#5,1_ = -0.36065573770491804
storage_constraint_upper_Basin_#5,1_: -1 basin_storage_change_Basin_#5_ + 1 level_demand_error_Basin_#5,1,upper,first_ - 1 storage_slack_upper_Basin_#5,1_ = -1.278688524590164
average_flow_unit_error_constraint_2_: -0.5 user_demand_error_UserDemand_#3,2,first_ - 0.5 user_demand_error_UserDemand_#6,2,first_ + 1 average_flow_unit_error_2_ = 0
user_demand_fairness_error_constraint_UserDemand_#3,2_: -1 user_demand_error_UserDemand_#3,2,first_ + 1 user_demand_error_UserDemand_#3,2,second_ + 1 average_flow_unit_error_2_ - 1 user_demand_fairness_error_slack_UserDemand_#3,2_ = 0
user_demand_fairness_error_constraint_UserDemand_#6,2_: -1 user_demand_error_UserDemand_#6,2,first_ + 1 user_demand_error_UserDemand_#6,2,second_ + 1 average_flow_unit_error_2_ - 1 user_demand_fairness_error_slack_UserDemand_#6,2_ = 0
average_storage_unit_error_constraint_1,upper_: -1 level_demand_error_Basin_#5,1,upper,first_ + 1 average_storage_unit_error_1,upper_ = 0
average_storage_unit_error_constraint_1,lower_: -1 level_demand_error_Basin_#5,1,lower,first_ + 1 average_storage_unit_error_1,lower_ = 0
level_demand_fairness_error_constraint_Basin_#5,1,lower_: -1 level_demand_error_Basin_#5,1,lower,first_ + 1 level_demand_error_Basin_#5,1,lower,second_ + 1 average_storage_unit_error_1,lower_ - 1 level_demand_fairness_error_slack_Basin_#5,1,lower_ = 0
level_demand_fairness_error_constraint_Basin_#5,1,upper_: -1 level_demand_error_Basin_#5,1,upper,first_ + 1 level_demand_error_Basin_#5,1,upper,second_ + 1 average_storage_unit_error_1,upper_ - 1 level_demand_fairness_error_slack_Basin_#5,1,upper_ = 0
flow_change_constraint_Outlet_#4,_1_: 1 flow_(Basin_#2,_Outlet_#4)_ + 1 flow_change_Outlet_#4_ - 1 flow_change_slack_Outlet_#4,_1_ = 0
flow_change_constraint_Outlet_#4,1_: -1 flow_(Basin_#2,_Outlet_#4)_ + 1 flow_change_Outlet_#4_ - 1 flow_change_slack_Outlet_#4,1_ = 0
Bounds
basin_storage_change_Basin_#2_ >= -1.180327868852459
basin_storage_change_Basin_#5_ >= -1.180327868852459
0 <= low_storage_factor_Basin_#2_ <= 1
0 <= low_storage_factor_Basin_#5_ <= 1
0 <= flow_(Basin_#2,_UserDemand_#3)_ <= 0.17704918032786887
flow_(Basin_#2,_Outlet_#4)_ = 0
flow_(Outlet_#4,_Basin_#5)_ = 0
0 <= flow_(Basin_#5,_UserDemand_#6)_ <= 0.17704918032786887
0 <= flow_(UserDemand_#3,_Basin_#2)_ <= 0.17704918032786887
0 <= flow_(UserDemand_#6,_Basin_#5)_ <= 0.17704918032786887
0 <= user_demand_allocated_UserDemand_#3,2_ <= 0.17704918032786887
0 <= user_demand_allocated_UserDemand_#6,2_ <= 0.17704918032786887
0 <= user_demand_error_UserDemand_#3,2,first_ <= 1
0 <= user_demand_error_UserDemand_#3,2,second_ <= 1
0 <= user_demand_error_UserDemand_#6,2,first_ <= 1
0 <= user_demand_error_UserDemand_#6,2,second_ <= 1
user_demand_relative_error_slack_UserDemand_#3,2_ >= 0
user_demand_relative_error_slack_UserDemand_#6,2_ >= 0
level_demand_error_Basin_#5,1,lower,first_ >= 0
level_demand_error_Basin_#5,1,lower,second_ >= 0
level_demand_error_Basin_#5,1,upper,first_ >= 0
level_demand_error_Basin_#5,1,upper,second_ >= 0
storage_slack_lower_Basin_#5,1_ >= 0
storage_slack_upper_Basin_#5,1_ >= 0
0 <= average_flow_unit_error_2_ <= 1
user_demand_fairness_error_slack_UserDemand_#3,2_ >= 0
user_demand_fairness_error_slack_UserDemand_#6,2_ >= 0
average_storage_unit_error_1,lower_ >= 0
average_storage_unit_error_1,upper_ >= 0
level_demand_fairness_error_slack_Basin_#5,1,lower_ >= 0
level_demand_fairness_error_slack_Basin_#5,1,upper_ >= 0
flow_change_Outlet_#4_ >= 0
flow_change_slack_Outlet_#4,_1_ >= 0
flow_change_slack_Outlet_#4,1_ >= 0
End
