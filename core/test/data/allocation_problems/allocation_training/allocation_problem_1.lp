\ File written by HiGHS .lp file handler
min
 obj: -10 flow_(TabulatedRatingCurve_#8,_Basin_#3)_ -10 flow_(TabulatedRatingCurve_#4,_Terminal_#5)_ 
st
 volume_conservation_Basin_#3_: +1 basin_storage_change_Basin_#3_ -1 flow_(FlowBoundary_#2,_Basin_#3)_ -1 flow_(UserDemand_#6,_Basin_#3)_ -1 flow_(UserDemand_#9,_Basin_#3)_ -1 flow_(TabulatedRatingCurve_#8,_Basin_#3)_ +1 flow_(Basin_#3,_TabulatedRatingCurve_#4)_ -1 flow_(UserDemand_#10,_Basin_#3)_ = +0
 volume_conservation_Basin_#7_: +1 basin_storage_change_Basin_#7_ -1 flow_(FlowBoundary_#1,_Basin_#7)_ +1 flow_(Basin_#7,_UserDemand_#6)_ +1 flow_(Basin_#7,_UserDemand_#9)_ +1 flow_(Basin_#7,_TabulatedRatingCurve_#8)_ +1 flow_(Basin_#7,_UserDemand_#10)_ = +0
 flow_conservation_tabulated_rating_curve_TabulatedRatingCurve_#4_: +1 flow_(Basin_#3,_TabulatedRatingCurve_#4)_ -1 flow_(TabulatedRatingCurve_#4,_Terminal_#5)_ = +0
 flow_conservation_tabulated_rating_curve_TabulatedRatingCurve_#8_: +1 flow_(Basin_#7,_TabulatedRatingCurve_#8)_ -1 flow_(TabulatedRatingCurve_#8,_Basin_#3)_ = +0
 tabulated_rating_curve_constraint_TabulatedRatingCurve_#4_: -0.46298051358305808 basin_storage_change_Basin_#3_ -0.074729008796665275 low_storage_factor_Basin_#3_ +1 flow_(Basin_#3,_TabulatedRatingCurve_#4)_ = +0
 tabulated_rating_curve_constraint_TabulatedRatingCurve_#8_: -0.056257584311304967 basin_storage_change_Basin_#7_ -0.085005186388394133 low_storage_factor_Basin_#7_ +1 flow_(Basin_#7,_TabulatedRatingCurve_#8)_ = +0
 user_demand_allocated_sum_constraint_UserDemand_#6_: +1 flow_(Basin_#7,_UserDemand_#6)_ -1 user_demand_allocated_(UserDemand_#6,_priority_4)_ = +0
 user_demand_allocated_sum_constraint_UserDemand_#9_: +1 flow_(Basin_#7,_UserDemand_#9)_ -1 user_demand_allocated_(UserDemand_#9,_priority_3)_ = +0
 user_demand_allocated_sum_constraint_UserDemand_#10_: +1 flow_(Basin_#7,_UserDemand_#10)_ -1 user_demand_allocated_(UserDemand_#10,_priority_2)_ = +0
 user_demand_relative_error_constraint_(UserDemand_#6,_priority_4)_: +1 user_demand_allocated_(UserDemand_#6,_priority_4)_ -1 user_demand_relative_error_slack_(UserDemand_#6,_priority_4)_ = +0
 user_demand_relative_error_constraint_(UserDemand_#9,_priority_3)_: +1 user_demand_allocated_(UserDemand_#9,_priority_3)_ +0.001382890544212067 user_demand_error_first_(UserDemand_#9,_priority_3)_ -1 user_demand_relative_error_slack_(UserDemand_#9,_priority_3)_ = +0.001382890544212067
 user_demand_relative_error_constraint_(UserDemand_#10,_priority_2)_: +1 user_demand_allocated_(UserDemand_#10,_priority_2)_ +0.002765781088424134 user_demand_error_first_(UserDemand_#10,_priority_2)_ -1 user_demand_relative_error_slack_(UserDemand_#10,_priority_2)_ = +0.002765781088424134
 user_demand_return_flow_UserDemand_#6_: +1 flow_(UserDemand_#6,_Basin_#3)_ = +0
 user_demand_return_flow_UserDemand_#9_: -0.40000000000000002 flow_(Basin_#7,_UserDemand_#9)_ +1 flow_(UserDemand_#9,_Basin_#3)_ = +0
 user_demand_return_flow_UserDemand_#10_: -0.5 flow_(Basin_#7,_UserDemand_#10)_ +1 flow_(UserDemand_#10,_Basin_#3)_ = +0
 storage_constraint_lower_(Basin_#7,_priority_1)_: +1 basin_storage_change_Basin_#7_ +1 level_demand_error_lower_first_(Basin_#7,_priority_1)_ -1 storage_slack_lower_(Basin_#7,_priority_1)_ = -0.76695121118705656
 storage_constraint_upper_(Basin_#7,_priority_1)_: -1 basin_storage_change_Basin_#7_ +1 level_demand_error_upper_first_(Basin_#7,_priority_1)_ -1 storage_slack_upper_(Basin_#7,_priority_1)_ = -0.90724266525486696
 average_flow_unit_error_constraint_priority_2_: -1 user_demand_error_first_(UserDemand_#10,_priority_2)_ +1 average_flow_unit_error_priority_2_ = +0
 average_flow_unit_error_constraint_priority_3_: -1 user_demand_error_first_(UserDemand_#9,_priority_3)_ +1 average_flow_unit_error_priority_3_ = +0
 average_flow_unit_error_constraint_priority_4_: +1 average_flow_unit_error_priority_4_ = +0
 user_demand_fairness_error_constraint_(UserDemand_#6,_priority_4)_: -1 user_demand_error_first_(UserDemand_#6,_priority_4)_ +1 user_demand_error_second_(UserDemand_#6,_priority_4)_ -1 user_demand_fairness_error_slack_(UserDemand_#6,_priority_4)_ +1 average_flow_unit_error_priority_4_ = +0
 user_demand_fairness_error_constraint_(UserDemand_#9,_priority_3)_: -1 user_demand_error_first_(UserDemand_#9,_priority_3)_ +1 user_demand_error_second_(UserDemand_#9,_priority_3)_ -1 user_demand_fairness_error_slack_(UserDemand_#9,_priority_3)_ +1 average_flow_unit_error_priority_3_ = +0
 user_demand_fairness_error_constraint_(UserDemand_#10,_priority_2)_: -1 user_demand_error_first_(UserDemand_#10,_priority_2)_ +1 user_demand_error_second_(UserDemand_#10,_priority_2)_ -1 user_demand_fairness_error_slack_(UserDemand_#10,_priority_2)_ +1 average_flow_unit_error_priority_2_ = +0
 average_storage_unit_error_constraint_(priority_1,_lower)_: -1 level_demand_error_lower_first_(Basin_#7,_priority_1)_ +1 average_storage_unit_error_lower_priority_1_ = +0
 average_storage_unit_error_constraint_(priority_1,_upper)_: -1 level_demand_error_upper_first_(Basin_#7,_priority_1)_ +1 average_storage_unit_error_upper_priority_1_ = +0
 level_demand_fairness_error_constraint_(Basin_#7,_priority_1,_lower)_: -1 level_demand_error_lower_first_(Basin_#7,_priority_1)_ +1 level_demand_error_lower_second_(Basin_#7,_priority_1)_ -1 level_demand_fairness_error_slack_lower_(Basin_#7,_priority_1)_ +1 average_storage_unit_error_lower_priority_1_ = +0
 level_demand_fairness_error_constraint_(Basin_#7,_priority_1,_upper)_: -1 level_demand_error_upper_first_(Basin_#7,_priority_1)_ +1 level_demand_error_upper_second_(Basin_#7,_priority_1)_ -1 level_demand_fairness_error_slack_upper_(Basin_#7,_priority_1)_ +1 average_storage_unit_error_upper_priority_1_ = +0
bounds
 -0.15041320931626825 <= basin_storage_change_Basin_#3_
 -1.6955853817492164 <= basin_storage_change_Basin_#7_
 low_storage_factor_Basin_#3_ <= 1
 low_storage_factor_Basin_#7_ <= 1
 flow_(FlowBoundary_#1,_Basin_#7)_ = 0.032705361370615381
 flow_(FlowBoundary_#2,_Basin_#3)_ = 0.00013828905442120671
 flow_(Basin_#7,_UserDemand_#6)_ = 0
 flow_(UserDemand_#6,_Basin_#3)_ = 0
 flow_(Basin_#7,_UserDemand_#9)_ <= 0.001382890544212067
 flow_(UserDemand_#9,_Basin_#3)_ <= 0.001382890544212067
 flow_(Basin_#7,_TabulatedRatingCurve_#8)_ free
 flow_(TabulatedRatingCurve_#8,_Basin_#3)_ free
 flow_(Basin_#3,_TabulatedRatingCurve_#4)_ free
 flow_(Basin_#7,_UserDemand_#10)_ <= 0.002765781088424134
 flow_(UserDemand_#10,_Basin_#3)_ <= 0.002765781088424134
 flow_(TabulatedRatingCurve_#4,_Terminal_#5)_ free
 user_demand_allocated_(UserDemand_#6,_priority_4)_ = 0
 user_demand_allocated_(UserDemand_#9,_priority_3)_ <= 0.001382890544212067
 user_demand_allocated_(UserDemand_#10,_priority_2)_ <= 0.002765781088424134
 user_demand_error_first_(UserDemand_#6,_priority_4)_ <= 1
 user_demand_error_first_(UserDemand_#9,_priority_3)_ <= 1
 user_demand_error_first_(UserDemand_#10,_priority_2)_ <= 1
 user_demand_error_second_(UserDemand_#6,_priority_4)_ <= 1
 user_demand_error_second_(UserDemand_#9,_priority_3)_ <= 1
 user_demand_error_second_(UserDemand_#10,_priority_2)_ <= 1
 tabulated_rating_curve_capacity_slack_TabulatedRatingCurve_#4_ = 0
 tabulated_rating_curve_capacity_slack_TabulatedRatingCurve_#8_ = 0
 average_flow_unit_error_priority_2_ <= 1
 average_flow_unit_error_priority_3_ <= 1
 average_flow_unit_error_priority_4_ <= 1
 flow_change_TabulatedRatingCurve_#4_ = 0
 flow_change_TabulatedRatingCurve_#8_ = 0
 flow_change_slack_negative_TabulatedRatingCurve_#4_ = 0
 flow_change_slack_negative_TabulatedRatingCurve_#8_ = 0
 flow_change_slack_positive_TabulatedRatingCurve_#4_ = 0
 flow_change_slack_positive_TabulatedRatingCurve_#8_ = 0
end
