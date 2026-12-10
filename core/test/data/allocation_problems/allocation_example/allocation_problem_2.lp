\ File written by HiGHS .lp file handler
min
 obj: -10 flow_(TabulatedRatingCurve_#7,_Terminal_#8)_ +20 flow_(LinearResistance_#4,_Basin_#5)_ 
st
 volume_conservation_Basin_#2_: +1 basin_storage_change_Basin_#2_ -1 flow_(FlowBoundary_#1,_Basin_#2)_ +1 flow_(Basin_#2,_UserDemand_#3)_ +1 flow_(Basin_#2,_LinearResistance_#4)_ -1 flow_(UserDemand_#3,_Basin_#2)_ = +0
 volume_conservation_Basin_#5_: +1 basin_storage_change_Basin_#5_ +1 flow_(Basin_#5,_UserDemand_#6)_ +1 flow_(Basin_#5,_TabulatedRatingCurve_#7)_ -1 flow_(UserDemand_#6,_Basin_#5)_ -1 flow_(LinearResistance_#4,_Basin_#5)_ = +0
 flow_conservation_linear_resistance_LinearResistance_#4_: +1 flow_(Basin_#2,_LinearResistance_#4)_ -1 flow_(LinearResistance_#4,_Basin_#5)_ = +0
 flow_conservation_tabulated_rating_curve_TabulatedRatingCurve_#7_: +1 flow_(Basin_#5,_TabulatedRatingCurve_#7)_ -1 flow_(TabulatedRatingCurve_#7,_Terminal_#8)_ = +0
 linear_resistance_constraint_LinearResistance_#4_: -1.8 basin_storage_change_Basin_#2_ +1.8 basin_storage_change_Basin_#5_ -0.19405208028479159 low_storage_factor_Basin_#2_ +1 flow_(Basin_#2,_LinearResistance_#4)_ = +0
 tabulated_rating_curve_constraint_TabulatedRatingCurve_#7_: -0.55776847447326727 basin_storage_change_Basin_#5_ -0.14922033866985171 low_storage_factor_Basin_#5_ +1 flow_(Basin_#5,_TabulatedRatingCurve_#7)_ = +0
 user_demand_allocated_sum_constraint_UserDemand_#3_: +1 flow_(Basin_#2,_UserDemand_#3)_ -1 user_demand_allocated_(UserDemand_#3,_priority_1)_ = +0
 user_demand_allocated_sum_constraint_UserDemand_#6_: +1 flow_(Basin_#5,_UserDemand_#6)_ -1 user_demand_allocated_(UserDemand_#6,_priority_3)_ = +0
 user_demand_relative_error_constraint_(UserDemand_#3,_priority_1)_: +1 user_demand_allocated_(UserDemand_#3,_priority_1)_ +0.24003540521496733 user_demand_error_first_(UserDemand_#3,_priority_1)_ -1 user_demand_relative_error_slack_(UserDemand_#3,_priority_1)_ = +0.24003540521496733
 user_demand_relative_error_constraint_(UserDemand_#6,_priority_3)_: +1 user_demand_allocated_(UserDemand_#6,_priority_3)_ +0.1600236034766449 user_demand_error_first_(UserDemand_#6,_priority_3)_ -1 user_demand_relative_error_slack_(UserDemand_#6,_priority_3)_ = +0.1600236034766449
 user_demand_return_flow_UserDemand_#3_: +1 flow_(UserDemand_#3,_Basin_#2)_ = +0
 user_demand_return_flow_UserDemand_#6_: +1 flow_(UserDemand_#6,_Basin_#5)_ = +0
 average_flow_unit_error_constraint_priority_1_: -1 user_demand_error_first_(UserDemand_#3,_priority_1)_ +1 average_flow_unit_error_priority_1_ = +0
 average_flow_unit_error_constraint_priority_3_: -1 user_demand_error_first_(UserDemand_#6,_priority_3)_ +1 average_flow_unit_error_priority_3_ = +0
 user_demand_fairness_error_constraint_(UserDemand_#3,_priority_1)_: -1 user_demand_error_first_(UserDemand_#3,_priority_1)_ +1 user_demand_error_second_(UserDemand_#3,_priority_1)_ -1 user_demand_fairness_error_slack_(UserDemand_#3,_priority_1)_ +1 average_flow_unit_error_priority_1_ = +0
 user_demand_fairness_error_constraint_(UserDemand_#6,_priority_3)_: -1 user_demand_error_first_(UserDemand_#6,_priority_3)_ +1 user_demand_error_second_(UserDemand_#6,_priority_3)_ -1 user_demand_fairness_error_slack_(UserDemand_#6,_priority_3)_ +1 average_flow_unit_error_priority_3_ = +0
bounds
 -1.313053339539086 <= basin_storage_change_Basin_#2_
 -1.2052466282697574 <= basin_storage_change_Basin_#5_
 low_storage_factor_Basin_#2_ <= 1
 low_storage_factor_Basin_#5_ <= 1
 flow_(FlowBoundary_#1,_Basin_#2)_ = 0.32004720695328981
 flow_(Basin_#2,_UserDemand_#3)_ <= 0.24003540521496733
 flow_(Basin_#2,_LinearResistance_#4)_ free
 flow_(Basin_#5,_UserDemand_#6)_ <= 0.1600236034766449
 flow_(Basin_#5,_TabulatedRatingCurve_#7)_ free
 flow_(TabulatedRatingCurve_#7,_Terminal_#8)_ free
 flow_(UserDemand_#3,_Basin_#2)_ <= 0.24003540521496733
 flow_(UserDemand_#6,_Basin_#5)_ <= 0.1600236034766449
 flow_(LinearResistance_#4,_Basin_#5)_ free
 user_demand_allocated_(UserDemand_#3,_priority_1)_ <= 0.24003540521496733
 user_demand_allocated_(UserDemand_#6,_priority_3)_ <= 0.1600236034766449
 user_demand_error_first_(UserDemand_#3,_priority_1)_ <= 1
 user_demand_error_first_(UserDemand_#6,_priority_3)_ <= 1
 user_demand_error_second_(UserDemand_#3,_priority_1)_ <= 1
 user_demand_error_second_(UserDemand_#6,_priority_3)_ <= 1
 tabulated_rating_curve_capacity_slack_TabulatedRatingCurve_#7_ = 0
 average_flow_unit_error_priority_1_ <= 1
 average_flow_unit_error_priority_3_ <= 1
 flow_change_TabulatedRatingCurve_#7_ = 0
 flow_change_slack_negative_TabulatedRatingCurve_#7_ = 0
 flow_change_slack_positive_TabulatedRatingCurve_#7_ = 0
end
