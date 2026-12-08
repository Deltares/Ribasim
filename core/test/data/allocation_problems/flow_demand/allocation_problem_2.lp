\ File written by HiGHS .lp file handler
min
 obj: +1000 flow_(LevelBoundary_#1,_TabulatedRatingCurve_#2)_ -10 flow_(TabulatedRatingCurve_#2,_Basin_#3)_ 
st
 volume_conservation_Basin_#3_: +1 basin_storage_change_Basin_#3_ -1 flow_(TabulatedRatingCurve_#2,_Basin_#3)_ +1 flow_(Basin_#3,_UserDemand_#4)_ +1 flow_(Basin_#3,_UserDemand_#6)_ = +0
 volume_conservation_Basin_#7_: +1 basin_storage_change_Basin_#7_ -1 flow_(UserDemand_#4,_Basin_#7)_ +1 flow_(Basin_#7,_UserDemand_#8)_ -1 flow_(UserDemand_#8,_Basin_#7)_ -1 flow_(UserDemand_#6,_Basin_#7)_ = +0
 flow_conservation_tabulated_rating_curve_TabulatedRatingCurve_#2_: +1 flow_(LevelBoundary_#1,_TabulatedRatingCurve_#2)_ -1 flow_(TabulatedRatingCurve_#2,_Basin_#3)_ = +0
 tabulated_rating_curve_constraint_TabulatedRatingCurve_#2_: +1 flow_(LevelBoundary_#1,_TabulatedRatingCurve_#2)_ = +0.0021580577480267761
 user_demand_allocated_sum_constraint_UserDemand_#4_: +1 flow_(Basin_#3,_UserDemand_#4)_ -1 user_demand_allocated_(UserDemand_#4,_priority_3)_ = +0
 user_demand_allocated_sum_constraint_UserDemand_#6_: +1 flow_(Basin_#3,_UserDemand_#6)_ -1 user_demand_allocated_(UserDemand_#6,_priority_1)_ = +0
 user_demand_allocated_sum_constraint_UserDemand_#8_: +1 flow_(Basin_#7,_UserDemand_#8)_ -1 user_demand_allocated_(UserDemand_#8,_priority_4)_ = +0
 user_demand_relative_error_constraint_(UserDemand_#4,_priority_3)_: +1 user_demand_allocated_(UserDemand_#4,_priority_3)_ +0.001079028874013388 user_demand_error_first_(UserDemand_#4,_priority_3)_ -1 user_demand_relative_error_slack_(UserDemand_#4,_priority_3)_ = +0.001079028874013388
 user_demand_relative_error_constraint_(UserDemand_#6,_priority_1)_: +1 user_demand_allocated_(UserDemand_#6,_priority_1)_ +0.001079028874013388 user_demand_error_first_(UserDemand_#6,_priority_1)_ -1 user_demand_relative_error_slack_(UserDemand_#6,_priority_1)_ = +0.001079028874013388
 user_demand_relative_error_constraint_(UserDemand_#8,_priority_4)_: +1 user_demand_allocated_(UserDemand_#8,_priority_4)_ +0.0021580577480267761 user_demand_error_first_(UserDemand_#8,_priority_4)_ -1 user_demand_relative_error_slack_(UserDemand_#8,_priority_4)_ = +0.0021580577480267761
 user_demand_return_flow_UserDemand_#4_: -1 flow_(Basin_#3,_UserDemand_#4)_ +1 flow_(UserDemand_#4,_Basin_#7)_ = +0
 user_demand_return_flow_UserDemand_#6_: -1 flow_(Basin_#3,_UserDemand_#6)_ +1 flow_(UserDemand_#6,_Basin_#7)_ = +0
 user_demand_return_flow_UserDemand_#8_: -1 flow_(Basin_#7,_UserDemand_#8)_ +1 flow_(UserDemand_#8,_Basin_#7)_ = +0
 flow_demand_allocated_sum_constraint_TabulatedRatingCurve_#2_: +1 flow_(LevelBoundary_#1,_TabulatedRatingCurve_#2)_ -1 flow_demand_allocated_(TabulatedRatingCurve_#2,_priority_2)_ -1 flow_demand_extra_TabulatedRatingCurve_#2_ = +0
 flow_demand_relative_error_constraint_(TabulatedRatingCurve_#2,_priority_2)_: +1 flow_demand_allocated_(TabulatedRatingCurve_#2,_priority_2)_ +0.0021580577480267761 flow_demand_error_first_(TabulatedRatingCurve_#2,_priority_2)_ -1 flow_demand_relative_error_slack_(TabulatedRatingCurve_#2,_priority_2)_ = +0.0021580577480267761
 average_flow_unit_error_constraint_priority_1_: -1 user_demand_error_first_(UserDemand_#6,_priority_1)_ +1 average_flow_unit_error_priority_1_ = +0
 average_flow_unit_error_constraint_priority_2_: -1 flow_demand_error_first_(TabulatedRatingCurve_#2,_priority_2)_ +1 average_flow_unit_error_priority_2_ = +0
 average_flow_unit_error_constraint_priority_3_: -1 user_demand_error_first_(UserDemand_#4,_priority_3)_ +1 average_flow_unit_error_priority_3_ = +0
 average_flow_unit_error_constraint_priority_4_: -1 user_demand_error_first_(UserDemand_#8,_priority_4)_ +1 average_flow_unit_error_priority_4_ = +0
 user_demand_fairness_error_constraint_(UserDemand_#4,_priority_3)_: -1 user_demand_error_first_(UserDemand_#4,_priority_3)_ +1 user_demand_error_second_(UserDemand_#4,_priority_3)_ -1 user_demand_fairness_error_slack_(UserDemand_#4,_priority_3)_ +1 average_flow_unit_error_priority_3_ = +0
 user_demand_fairness_error_constraint_(UserDemand_#6,_priority_1)_: -1 user_demand_error_first_(UserDemand_#6,_priority_1)_ +1 user_demand_error_second_(UserDemand_#6,_priority_1)_ -1 user_demand_fairness_error_slack_(UserDemand_#6,_priority_1)_ +1 average_flow_unit_error_priority_1_ = +0
 user_demand_fairness_error_constraint_(UserDemand_#8,_priority_4)_: -1 user_demand_error_first_(UserDemand_#8,_priority_4)_ +1 user_demand_error_second_(UserDemand_#8,_priority_4)_ -1 user_demand_fairness_error_slack_(UserDemand_#8,_priority_4)_ +1 average_flow_unit_error_priority_4_ = +0
 flow_demand_fairness_error_constraint_(TabulatedRatingCurve_#2,_priority_2)_: -1 flow_demand_error_first_(TabulatedRatingCurve_#2,_priority_2)_ +1 flow_demand_error_second_(TabulatedRatingCurve_#2,_priority_2)_ -1 flow_demand_fairness_error_slack_(TabulatedRatingCurve_#2,_priority_2)_ +1 average_flow_unit_error_priority_2_ = +0
bounds
 -0.33303360309055186 <= basin_storage_change_Basin_#3_
 -0.33663036600392982 <= basin_storage_change_Basin_#7_
 low_storage_factor_Basin_#3_ <= 1
 low_storage_factor_Basin_#7_ <= 1
 flow_(LevelBoundary_#1,_TabulatedRatingCurve_#2)_ free
 flow_(TabulatedRatingCurve_#2,_Basin_#3)_ free
 flow_(Basin_#3,_UserDemand_#4)_ <= 0.001079028874013388
 flow_(UserDemand_#4,_Basin_#7)_ <= 0.001079028874013388
 flow_(Basin_#7,_UserDemand_#8)_ <= 0.0021580577480267761
 flow_(UserDemand_#8,_Basin_#7)_ <= 0.0021580577480267761
 flow_(Basin_#3,_UserDemand_#6)_ <= 0.001079028874013388
 flow_(UserDemand_#6,_Basin_#7)_ <= 0.001079028874013388
 user_demand_allocated_(UserDemand_#4,_priority_3)_ <= 0.001079028874013388
 user_demand_allocated_(UserDemand_#6,_priority_1)_ <= 0.001079028874013388
 user_demand_allocated_(UserDemand_#8,_priority_4)_ <= 0.0021580577480267761
 user_demand_error_first_(UserDemand_#4,_priority_3)_ <= 1
 user_demand_error_first_(UserDemand_#6,_priority_1)_ <= 1
 user_demand_error_first_(UserDemand_#8,_priority_4)_ <= 1
 user_demand_error_second_(UserDemand_#4,_priority_3)_ <= 1
 user_demand_error_second_(UserDemand_#6,_priority_1)_ <= 1
 user_demand_error_second_(UserDemand_#8,_priority_4)_ <= 1
 -inf <= flow_demand_allocated_(TabulatedRatingCurve_#2,_priority_2)_ <= 0.0021580577480267761
 flow_demand_error_first_(TabulatedRatingCurve_#2,_priority_2)_ <= 1
 flow_demand_error_second_(TabulatedRatingCurve_#2,_priority_2)_ <= 1
 tabulated_rating_curve_capacity_slack_TabulatedRatingCurve_#2_ = 0
 average_flow_unit_error_priority_1_ <= 1
 average_flow_unit_error_priority_2_ <= 1
 average_flow_unit_error_priority_3_ <= 1
 average_flow_unit_error_priority_4_ <= 1
 flow_change_TabulatedRatingCurve_#2_ = 0
 flow_change_slack_negative_TabulatedRatingCurve_#2_ = 0
 flow_change_slack_positive_TabulatedRatingCurve_#2_ = 0
end
