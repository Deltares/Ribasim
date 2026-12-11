\ File written by HiGHS .lp file handler
min
 obj: +1 flow_change_TabulatedRatingCurve_#2_ 
st
 volume_conservation_Basin_#1_: +1 basin_storage_change_Basin_#1_ +1 flow_(Basin_#1,_TabulatedRatingCurve_#2)_ = +0
 flow_conservation_tabulated_rating_curve_TabulatedRatingCurve_#2_: +1 flow_(Basin_#1,_TabulatedRatingCurve_#2)_ -1 flow_(TabulatedRatingCurve_#2,_Terminal_#3)_ = +0
 tabulated_rating_curve_capacity_constraint_TabulatedRatingCurve_#2_: -0.0029107616735479323 basin_storage_change_Basin_#1_ +1 flow_(Basin_#1,_TabulatedRatingCurve_#2)_ +1 tabulated_rating_curve_capacity_slack_TabulatedRatingCurve_#2_ = +0.0012911178455991563
 storage_constraint_lower_(Basin_#1,_priority_1)_: +1 basin_storage_change_Basin_#1_ +1 level_demand_error_lower_first_(Basin_#1,_priority_1)_ -1 storage_slack_lower_(Basin_#1,_priority_1)_ = -0.39827590953595032
 storage_constraint_upper_(Basin_#1,_priority_1)_: -1 basin_storage_change_Basin_#1_ +1 level_demand_error_upper_first_(Basin_#1,_priority_1)_ -1 storage_slack_upper_(Basin_#1,_priority_1)_ = +0.19806039822794413
 average_storage_unit_error_constraint_(priority_1,_lower)_: -1 level_demand_error_lower_first_(Basin_#1,_priority_1)_ +1 average_storage_unit_error_lower_priority_1_ = +0
 average_storage_unit_error_constraint_(priority_1,_upper)_: -1 level_demand_error_upper_first_(Basin_#1,_priority_1)_ +1 average_storage_unit_error_upper_priority_1_ = +0
 level_demand_fairness_error_constraint_(Basin_#1,_priority_1,_lower)_: -1 level_demand_error_lower_first_(Basin_#1,_priority_1)_ +1 level_demand_error_lower_second_(Basin_#1,_priority_1)_ -1 level_demand_fairness_error_slack_lower_(Basin_#1,_priority_1)_ +1 average_storage_unit_error_lower_priority_1_ = +0
 level_demand_fairness_error_constraint_(Basin_#1,_priority_1,_upper)_: -1 level_demand_error_upper_first_(Basin_#1,_priority_1)_ +1 level_demand_error_upper_second_(Basin_#1,_priority_1)_ -1 level_demand_fairness_error_slack_upper_(Basin_#1,_priority_1)_ +1 average_storage_unit_error_upper_priority_1_ = +0
 flow_change_constraint_(TabulatedRatingCurve_#2,_sign_minus_1)_: +1 flow_(Basin_#1,_TabulatedRatingCurve_#2)_ +1 flow_change_TabulatedRatingCurve_#2_ -1 flow_change_slack_negative_TabulatedRatingCurve_#2_ = +0.0012911162442452492
 flow_change_constraint_(TabulatedRatingCurve_#2,_sign_1)_: -1 flow_(Basin_#1,_TabulatedRatingCurve_#2)_ +1 flow_change_TabulatedRatingCurve_#2_ -1 flow_change_slack_positive_TabulatedRatingCurve_#2_ = -0.0012911162442452492
bounds
 -0.99892244345996883 <= basin_storage_change_Basin_#1_
 low_storage_factor_Basin_#1_ <= 1
end
