\ File written by HiGHS .lp file handler
min
 obj: +1 flow_change_TabulatedRatingCurve_#3_ 
st
 volume_conservation_Basin_#2_: +1 basin_storage_change_Basin_#2_ -1 flow_(FlowBoundary_#1,_Basin_#2)_ +1 flow_(Basin_#2,_TabulatedRatingCurve_#3)_ = +0
 volume_conservation_Basin_#4_: +1 basin_storage_change_Basin_#4_ -1 flow_(TabulatedRatingCurve_#3,_Basin_#4)_ = +0
 flow_conservation_tabulated_rating_curve_TabulatedRatingCurve_#3_: +1 flow_(Basin_#2,_TabulatedRatingCurve_#3)_ -1 flow_(TabulatedRatingCurve_#3,_Basin_#4)_ = +0
 tabulated_rating_curve_capacity_constraint_TabulatedRatingCurve_#3_: +1 flow_(Basin_#2,_TabulatedRatingCurve_#3)_ +1 tabulated_rating_curve_capacity_slack_TabulatedRatingCurve_#3_ = +0
 storage_constraint_lower_(Basin_#4,_priority_1)_: +1 basin_storage_change_Basin_#4_ +1 level_demand_error_lower_first_(Basin_#4,_priority_1)_ -1 storage_slack_lower_(Basin_#4,_priority_1)_ = +0.46468401486988847
 storage_constraint_upper_(Basin_#4,_priority_1)_: -1 basin_storage_change_Basin_#4_ +1 level_demand_error_upper_first_(Basin_#4,_priority_1)_ -1 storage_slack_upper_(Basin_#4,_priority_1)_ = -0.51115241635687736
 average_storage_unit_error_constraint_(priority_1,_lower)_: -1 level_demand_error_lower_first_(Basin_#4,_priority_1)_ +1 average_storage_unit_error_lower_priority_1_ = +0
 average_storage_unit_error_constraint_(priority_1,_upper)_: -1 level_demand_error_upper_first_(Basin_#4,_priority_1)_ +1 average_storage_unit_error_upper_priority_1_ = +0
 level_demand_fairness_error_constraint_(Basin_#4,_priority_1,_lower)_: -1 level_demand_error_lower_first_(Basin_#4,_priority_1)_ +1 level_demand_error_lower_second_(Basin_#4,_priority_1)_ -1 level_demand_fairness_error_slack_lower_(Basin_#4,_priority_1)_ +1 average_storage_unit_error_lower_priority_1_ = +0
 level_demand_fairness_error_constraint_(Basin_#4,_priority_1,_upper)_: -1 level_demand_error_upper_first_(Basin_#4,_priority_1)_ +1 level_demand_error_upper_second_(Basin_#4,_priority_1)_ -1 level_demand_fairness_error_slack_upper_(Basin_#4,_priority_1)_ +1 average_storage_unit_error_upper_priority_1_ = +0
 flow_change_constraint_(TabulatedRatingCurve_#3,_sign_minus_1)_: +1 flow_(Basin_#2,_TabulatedRatingCurve_#3)_ +1 flow_change_TabulatedRatingCurve_#3_ -1 flow_change_slack_negative_TabulatedRatingCurve_#3_ = -0
 flow_change_constraint_(TabulatedRatingCurve_#3,_sign_1)_: -1 flow_(Basin_#2,_TabulatedRatingCurve_#3)_ +1 flow_change_TabulatedRatingCurve_#3_ -1 flow_change_slack_positive_TabulatedRatingCurve_#3_ = +0
bounds
 -0.9795539033457249 <= basin_storage_change_Basin_#2_
 -0.69702602230483268 <= basin_storage_change_Basin_#4_
 low_storage_factor_Basin_#2_ <= 1
 low_storage_factor_Basin_#4_ <= 1
 flow_(FlowBoundary_#1,_Basin_#2)_ = 0.030111524163568774
end
