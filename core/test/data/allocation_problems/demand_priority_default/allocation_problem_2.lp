\ File written by HiGHS .lp file handler
min
 obj: +1000 flow_(LevelBoundary_#1,_TabulatedRatingCurve_#2)_ -10 flow_(TabulatedRatingCurve_#2,_Basin_#3)_ 
st
 volume_conservation_Basin_#3_: +1 basin_storage_change_Basin_#3_ -32400 flow_(TabulatedRatingCurve_#2,_Basin_#3)_ +32400 flow_(Basin_#3,_UserDemand_#4)_ = +0
 flow_conservation_tabulated_rating_curve_TabulatedRatingCurve_#2_: +1 flow_(LevelBoundary_#1,_TabulatedRatingCurve_#2)_ -1 flow_(TabulatedRatingCurve_#2,_Basin_#3)_ = +0
 tabulated_rating_curve_constraint_TabulatedRatingCurve_#2_: +0.00014996542035574051 basin_storage_change_Basin_#3_ +1 flow_(LevelBoundary_#1,_TabulatedRatingCurve_#2)_ = +0.00097722688097407482
 user_demand_allocated_sum_constraint_UserDemand_#4_: +1 flow_(Basin_#3,_UserDemand_#4)_ -1 user_demand_allocated_(UserDemand_#4,_priority_1)_ = +0
 user_demand_relative_error_constraint_(UserDemand_#4,_priority_1)_: +1 user_demand_allocated_(UserDemand_#4,_priority_1)_ +0.001 user_demand_error_first_(UserDemand_#4,_priority_1)_ >= +0.001
 user_demand_return_flow_UserDemand_#4_: -1 flow_(Basin_#3,_UserDemand_#4)_ +1 flow_(UserDemand_#4,_Terminal_#7)_ = +0
 flow_demand_allocated_sum_constraint_TabulatedRatingCurve_#2_: +1 flow_(LevelBoundary_#1,_TabulatedRatingCurve_#2)_ -1 flow_demand_allocated_(TabulatedRatingCurve_#2,_priority_1)_ -1 flow_demand_extra_TabulatedRatingCurve_#2_ = +0
 flow_demand_relative_error_constraint_(TabulatedRatingCurve_#2,_priority_1)_: +1 flow_demand_allocated_(TabulatedRatingCurve_#2,_priority_1)_ +0.002 flow_demand_error_first_(TabulatedRatingCurve_#2,_priority_1)_ >= +0.002
 storage_constraint_lower_(Basin_#3,_priority_2)_: +1 basin_storage_change_Basin_#3_ +1 level_demand_error_lower_first_(Basin_#3,_priority_2)_ >= -490.15183246086724
 storage_constraint_upper_(Basin_#3,_priority_2)_: -1 basin_storage_change_Basin_#3_ +1 level_demand_error_upper_first_(Basin_#3,_priority_2)_ >= -509.84816753913276
 average_flow_unit_error_constraint_priority_1_: -0.33333333333333331 user_demand_error_first_(UserDemand_#4,_priority_1)_ -0.66666666666666663 flow_demand_error_first_(TabulatedRatingCurve_#2,_priority_1)_ +1 average_flow_unit_error_priority_1_ = +0
 user_demand_fairness_error_constraint_(UserDemand_#4,_priority_1)_: -1 user_demand_error_first_(UserDemand_#4,_priority_1)_ +1 user_demand_error_second_(UserDemand_#4,_priority_1)_ +1 average_flow_unit_error_priority_1_ >= +0
 flow_demand_fairness_error_constraint_(TabulatedRatingCurve_#2,_priority_1)_: -1 flow_demand_error_first_(TabulatedRatingCurve_#2,_priority_1)_ +1 flow_demand_error_second_(TabulatedRatingCurve_#2,_priority_1)_ +1 average_flow_unit_error_priority_1_ >= +0
 average_storage_unit_error_constraint_(priority_2,_lower)_: -1 level_demand_error_lower_first_(Basin_#3,_priority_2)_ +1 average_storage_unit_error_lower_priority_2_ = +0
 average_storage_unit_error_constraint_(priority_2,_upper)_: -1 level_demand_error_upper_first_(Basin_#3,_priority_2)_ +1 average_storage_unit_error_upper_priority_2_ = +0
 level_demand_fairness_error_constraint_(Basin_#3,_priority_2,_lower)_: -1 level_demand_error_lower_first_(Basin_#3,_priority_2)_ +1 level_demand_error_lower_second_(Basin_#3,_priority_2)_ +1 average_storage_unit_error_lower_priority_2_ >= +0
 level_demand_fairness_error_constraint_(Basin_#3,_priority_2,_upper)_: -1 level_demand_error_upper_first_(Basin_#3,_priority_2)_ +1 level_demand_error_upper_second_(Basin_#3,_priority_2)_ +1 average_storage_unit_error_upper_priority_2_ >= +0
bounds
 -990.15183246086724 <= basin_storage_change_Basin_#3_
 low_storage_factor_Basin_#3_ <= 1
 flow_(LevelBoundary_#1,_TabulatedRatingCurve_#2)_ free
 flow_(TabulatedRatingCurve_#2,_Basin_#3)_ free
 flow_(Basin_#3,_UserDemand_#4)_ <= 0.001
 flow_(UserDemand_#4,_Terminal_#7)_ <= 0.001
 user_demand_allocated_(UserDemand_#4,_priority_1)_ <= 0.001
 user_demand_error_first_(UserDemand_#4,_priority_1)_ <= 1
 user_demand_error_second_(UserDemand_#4,_priority_1)_ <= 1
 -inf <= flow_demand_allocated_(TabulatedRatingCurve_#2,_priority_1)_ <= 0.002
 flow_demand_error_first_(TabulatedRatingCurve_#2,_priority_1)_ <= 1
 flow_demand_error_second_(TabulatedRatingCurve_#2,_priority_1)_ <= 1
 average_flow_unit_error_priority_1_ <= 1
 flow_change_TabulatedRatingCurve_#2_ = 0
end
