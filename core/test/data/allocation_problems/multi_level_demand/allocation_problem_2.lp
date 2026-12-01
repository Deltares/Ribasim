minimize
obj: 1 level_demand_error_Basin_#2,3,lower,second_ + 1 level_demand_error_Basin_#2,3,upper,second_
subject to
c1: -1 low_storage_factor_Basin_#2_ <= -1
c2: 1 level_demand_error_Basin_#2,1,lower,first_ + 1 level_demand_error_Basin_#2,1,upper,first_ <= 0
c3: 1 level_demand_error_Basin_#2,1,lower,second_ + 1 level_demand_error_Basin_#2,1,upper,second_ <= 0
c4: 1 user_demand_error_UserDemand_#4,2,first_ <= 0
c5: 1 user_demand_error_UserDemand_#4,2,second_ <= 0
c6: 1 level_demand_error_Basin_#2,3,lower,first_ + 1 level_demand_error_Basin_#2,3,upper,first_ <= 0
volume_conservation_Basin_#2_: 1 basin_storage_change_Basin_#2_ - 1 flow_(FlowBoundary_#1,_Basin_#2)_ + 1 flow_(Basin_#2,_UserDemand_#4)_ - 1 flow_(UserDemand_#4,_Basin_#2)_ = 0
user_demand_allocated_sum_constraint_UserDemand_#4_: 1 flow_(Basin_#2,_UserDemand_#4)_ - 1 user_demand_allocated_UserDemand_#4,2_ = 0
user_demand_relative_error_constraint_UserDemand_#4,2_: 1 user_demand_allocated_UserDemand_#4,2_ + 0.006965892501658926 user_demand_error_UserDemand_#4,2,first_ - 1 user_demand_relative_error_slack_UserDemand_#4,2_ = 0.006965892501658926
user_demand_return_flow_UserDemand_#4_: 1 flow_(UserDemand_#4,_Basin_#2)_ = 0
storage_constraint_lower_Basin_#2,1_: 1 basin_storage_change_Basin_#2_ + 1 level_demand_error_Basin_#2,1,lower,first_ - 1 storage_slack_lower_Basin_#2,1_ = -0.39814200398142013
storage_constraint_lower_Basin_#2,3_: 1 basin_storage_change_Basin_#2_ + 1 level_demand_error_Basin_#2,3,lower,first_ - 1 storage_slack_lower_Basin_#2,3_ = -0.19641672196416732
storage_constraint_upper_Basin_#2,1_: -1 basin_storage_change_Basin_#2_ + 1 level_demand_error_Basin_#2,1,upper,first_ - 1 storage_slack_upper_Basin_#2,1_ = -0.1911081619110816
storage_constraint_upper_Basin_#2,3_: -1 basin_storage_change_Basin_#2_ + 1 level_demand_error_Basin_#2,3,upper,first_ - 1 storage_slack_upper_Basin_#2,3_ = 0
average_flow_unit_error_constraint_2_: -1 user_demand_error_UserDemand_#4,2,first_ + 1 average_flow_unit_error_2_ = 0
user_demand_fairness_error_constraint_UserDemand_#4,2_: -1 user_demand_error_UserDemand_#4,2,first_ + 1 user_demand_error_UserDemand_#4,2,second_ + 1 average_flow_unit_error_2_ - 1 user_demand_fairness_error_slack_UserDemand_#4,2_ = 0
average_storage_unit_error_constraint_1,upper_: -1 level_demand_error_Basin_#2,1,upper,first_ + 1 average_storage_unit_error_1,upper_ = 0
average_storage_unit_error_constraint_3,upper_: -1 level_demand_error_Basin_#2,3,upper,first_ + 1 average_storage_unit_error_3,upper_ = 0
average_storage_unit_error_constraint_1,lower_: -1 level_demand_error_Basin_#2,1,lower,first_ + 1 average_storage_unit_error_1,lower_ = 0
average_storage_unit_error_constraint_3,lower_: -1 level_demand_error_Basin_#2,3,lower,first_ + 1 average_storage_unit_error_3,lower_ = 0
level_demand_fairness_error_constraint_Basin_#2,1,lower_: -1 level_demand_error_Basin_#2,1,lower,first_ + 1 level_demand_error_Basin_#2,1,lower,second_ + 1 average_storage_unit_error_1,lower_ - 1 level_demand_fairness_error_slack_Basin_#2,1,lower_ = 0
level_demand_fairness_error_constraint_Basin_#2,1,upper_: -1 level_demand_error_Basin_#2,1,upper,first_ + 1 level_demand_error_Basin_#2,1,upper,second_ + 1 average_storage_unit_error_1,upper_ - 1 level_demand_fairness_error_slack_Basin_#2,1,upper_ = 0
level_demand_fairness_error_constraint_Basin_#2,3,lower_: -1 level_demand_error_Basin_#2,3,lower,first_ + 1 level_demand_error_Basin_#2,3,lower,second_ + 1 average_storage_unit_error_3,lower_ - 1 level_demand_fairness_error_slack_Basin_#2,3,lower_ = 0
level_demand_fairness_error_constraint_Basin_#2,3,upper_: -1 level_demand_error_Basin_#2,3,upper,first_ + 1 level_demand_error_Basin_#2,3,upper,second_ + 1 average_storage_unit_error_3,upper_ - 1 level_demand_fairness_error_slack_Basin_#2,3,upper_ = 0
Bounds
basin_storage_change_Basin_#2_ >= -1.0325149303251495
0 <= low_storage_factor_Basin_#2_ <= 1
flow_(FlowBoundary_#1,_Basin_#2)_ = 0.006965892501658926
0 <= flow_(Basin_#2,_UserDemand_#4)_ <= 0.006965892501658926
0 <= flow_(UserDemand_#4,_Basin_#2)_ <= 0.006965892501658926
0 <= user_demand_allocated_UserDemand_#4,2_ <= 0.006965892501658926
0 <= user_demand_error_UserDemand_#4,2,first_ <= 1
0 <= user_demand_error_UserDemand_#4,2,second_ <= 1
user_demand_relative_error_slack_UserDemand_#4,2_ >= 0
level_demand_error_Basin_#2,1,lower,first_ >= 0
level_demand_error_Basin_#2,1,lower,second_ >= 0
level_demand_error_Basin_#2,1,upper,first_ >= 0
level_demand_error_Basin_#2,1,upper,second_ >= 0
level_demand_error_Basin_#2,3,lower,first_ >= 0
level_demand_error_Basin_#2,3,lower,second_ >= 0
level_demand_error_Basin_#2,3,upper,first_ >= 0
level_demand_error_Basin_#2,3,upper,second_ >= 0
storage_slack_lower_Basin_#2,1_ >= 0
storage_slack_lower_Basin_#2,3_ >= 0
storage_slack_upper_Basin_#2,1_ >= 0
storage_slack_upper_Basin_#2,3_ >= 0
0 <= average_flow_unit_error_2_ <= 1
user_demand_fairness_error_slack_UserDemand_#4,2_ >= 0
average_storage_unit_error_1,lower_ >= 0
average_storage_unit_error_3,lower_ >= 0
average_storage_unit_error_1,upper_ >= 0
average_storage_unit_error_3,upper_ >= 0
level_demand_fairness_error_slack_Basin_#2,1,lower_ >= 0
level_demand_fairness_error_slack_Basin_#2,1,upper_ >= 0
level_demand_fairness_error_slack_Basin_#2,3,lower_ >= 0
level_demand_fairness_error_slack_Basin_#2,3,upper_ >= 0
End
