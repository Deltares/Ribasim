minimize
obj: 1 flow_change_TabulatedRatingCurve_#2_
subject to
c1: -1 low_storage_factor_Basin_#1_ <= -1
c2: 1 level_demand_error_Basin_#1,1,lower,first_ + 1 level_demand_error_Basin_#1,1,upper,first_ <= 0.19677302761139528
c3: 1 level_demand_error_Basin_#1,1,lower,second_ + 1 level_demand_error_Basin_#1,1,upper,second_ <= 0
c4: -2 flow_(TabulatedRatingCurve_#2,_Terminal_#3)_ <= -0.002574741233097708
flow_conservation_tabulated_rating_curve_TabulatedRatingCurve_#2_: 1 flow_(Basin_#1,_TabulatedRatingCurve_#2)_ - 1 flow_(TabulatedRatingCurve_#2,_Terminal_#3)_ = 0
volume_conservation_Basin_#1_: 1 basin_storage_change_Basin_#1_ + 1 flow_(Basin_#1,_TabulatedRatingCurve_#2)_ = 0
tabulated_rating_curve_capacity_constraint_TabulatedRatingCurve_#2_: -0.0029107616735479323 basin_storage_change_Basin_#1_ + 1 flow_(Basin_#1,_TabulatedRatingCurve_#2)_ + 1 tabulated_rating_curve_capacity_slack_TabulatedRatingCurve_#2_ = 0.0012911178455991563
storage_constraint_lower_Basin_#1,1_: 1 basin_storage_change_Basin_#1_ + 1 level_demand_error_Basin_#1,1,lower,first_ - 1 storage_slack_lower_Basin_#1,1_ = -0.3982759095359503
storage_constraint_upper_Basin_#1,1_: -1 basin_storage_change_Basin_#1_ + 1 level_demand_error_Basin_#1,1,upper,first_ - 1 storage_slack_upper_Basin_#1,1_ = 0.19806039822794413
average_storage_unit_error_constraint_1,upper_: -1 level_demand_error_Basin_#1,1,upper,first_ + 1 average_storage_unit_error_1,upper_ = 0
average_storage_unit_error_constraint_1,lower_: -1 level_demand_error_Basin_#1,1,lower,first_ + 1 average_storage_unit_error_1,lower_ = 0
level_demand_fairness_error_constraint_Basin_#1,1,lower_: -1 level_demand_error_Basin_#1,1,lower,first_ + 1 level_demand_error_Basin_#1,1,lower,second_ + 1 average_storage_unit_error_1,lower_ - 1 level_demand_fairness_error_slack_Basin_#1,1,lower_ = 0
level_demand_fairness_error_constraint_Basin_#1,1,upper_: -1 level_demand_error_Basin_#1,1,upper,first_ + 1 level_demand_error_Basin_#1,1,upper,second_ + 1 average_storage_unit_error_1,upper_ - 1 level_demand_fairness_error_slack_Basin_#1,1,upper_ = 0
flow_change_constraint_TabulatedRatingCurve_#2,_1_: 1 flow_(Basin_#1,_TabulatedRatingCurve_#2)_ + 1 flow_change_TabulatedRatingCurve_#2_ - 1 flow_change_slack_TabulatedRatingCurve_#2,_1_ = 0.0012911162442452492
flow_change_constraint_TabulatedRatingCurve_#2,1_: -1 flow_(Basin_#1,_TabulatedRatingCurve_#2)_ + 1 flow_change_TabulatedRatingCurve_#2_ - 1 flow_change_slack_TabulatedRatingCurve_#2,1_ = -0.0012911162442452492
Bounds
basin_storage_change_Basin_#1_ >= -0.9989224434599688
0 <= low_storage_factor_Basin_#1_ <= 1
flow_(Basin_#1,_TabulatedRatingCurve_#2)_ >= 0
flow_(TabulatedRatingCurve_#2,_Terminal_#3)_ >= 0
tabulated_rating_curve_capacity_slack_TabulatedRatingCurve_#2_ >= 0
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
flow_change_TabulatedRatingCurve_#2_ >= 0
flow_change_slack_TabulatedRatingCurve_#2,_1_ >= 0
flow_change_slack_TabulatedRatingCurve_#2,1_ >= 0
End
