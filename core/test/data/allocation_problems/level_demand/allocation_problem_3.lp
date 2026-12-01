minimize
obj: 1 level_demand_error_Basin_#7,1,lower,second_ + 1 level_demand_error_Basin_#7,1,upper,second_
subject to
c1: -1 low_storage_factor_Basin_#7_ <= -1
c2: 1 level_demand_error_Basin_#7,1,lower,first_ + 1 level_demand_error_Basin_#7,1,upper,first_ <= 0
volume_conservation_Basin_#7_: 1 basin_storage_change_Basin_#7_ = 0
storage_constraint_lower_Basin_#7,1_: 1 basin_storage_change_Basin_#7_ + 1 level_demand_error_Basin_#7,1,lower,first_ - 1 storage_slack_lower_Basin_#7,1_ = -0.2857142857142857
storage_constraint_upper_Basin_#7,1_: -1 basin_storage_change_Basin_#7_ + 1 level_demand_error_Basin_#7,1,upper,first_ - 1 storage_slack_upper_Basin_#7,1_ = 0
average_storage_unit_error_constraint_1,upper_: -1 level_demand_error_Basin_#7,1,upper,first_ + 1 average_storage_unit_error_1,upper_ = 0
average_storage_unit_error_constraint_1,lower_: -1 level_demand_error_Basin_#7,1,lower,first_ + 1 average_storage_unit_error_1,lower_ = 0
level_demand_fairness_error_constraint_Basin_#7,1,lower_: -1 level_demand_error_Basin_#7,1,lower,first_ + 1 level_demand_error_Basin_#7,1,lower,second_ + 1 average_storage_unit_error_1,lower_ - 1 level_demand_fairness_error_slack_Basin_#7,1,lower_ = 0
level_demand_fairness_error_constraint_Basin_#7,1,upper_: -1 level_demand_error_Basin_#7,1,upper,first_ + 1 level_demand_error_Basin_#7,1,upper,second_ + 1 average_storage_unit_error_1,upper_ - 1 level_demand_fairness_error_slack_Basin_#7,1,upper_ = 0
Bounds
basin_storage_change_Basin_#7_ >= -0.5714285714285714
0 <= low_storage_factor_Basin_#7_ <= 1
level_demand_error_Basin_#7,1,lower,first_ >= 0
level_demand_error_Basin_#7,1,lower,second_ >= 0
level_demand_error_Basin_#7,1,upper,first_ >= 0
level_demand_error_Basin_#7,1,upper,second_ >= 0
storage_slack_lower_Basin_#7,1_ >= 0
storage_slack_upper_Basin_#7,1_ free
average_storage_unit_error_1,lower_ >= 0
average_storage_unit_error_1,upper_ >= 0
level_demand_fairness_error_slack_Basin_#7,1,lower_ >= 0
level_demand_fairness_error_slack_Basin_#7,1,upper_ >= 0
End
