\ File written by HiGHS .lp file handler
min
 obj: -10 flow_(TabulatedRatingCurve_#7,_Terminal_#8)_ +20 flow_(LinearResistance_#4,_Basin_#5)_ 
st
 volume_conservation_Basin_#2_: +1 basin_storage_change_Basin_#2_ -32400 flow_(FlowBoundary_#1,_Basin_#2)_ +32400 flow_(Basin_#2,_UserDemand_#3)_ +32400 flow_(Basin_#2,_LinearResistance_#4)_ -32400 flow_(UserDemand_#3,_Basin_#2)_ = +0
 volume_conservation_Basin_#5_: +1 basin_storage_change_Basin_#5_ +32400 flow_(Basin_#5,_UserDemand_#6)_ +32400 flow_(Basin_#5,_TabulatedRatingCurve_#7)_ -32400 flow_(UserDemand_#6,_Basin_#5)_ -32400 flow_(LinearResistance_#4,_Basin_#5)_ = +0
 flow_conservation_linear_resistance_LinearResistance_#4_: +1 flow_(Basin_#2,_LinearResistance_#4)_ -1 flow_(LinearResistance_#4,_Basin_#5)_ = +0
 flow_conservation_tabulated_rating_curve_TabulatedRatingCurve_#7_: +1 flow_(Basin_#5,_TabulatedRatingCurve_#7)_ -1 flow_(TabulatedRatingCurve_#7,_Terminal_#8)_ = +0
 linear_resistance_constraint_LinearResistance_#4_: -5.5555555555555558e-05 basin_storage_change_Basin_#2_ +5.5555555555555558e-05 basin_storage_change_Basin_#5_ -1.2126466100553328 low_storage_factor_Basin_#2_ +1 flow_(Basin_#2,_LinearResistance_#4)_ = +0
 tabulated_rating_curve_constraint_TabulatedRatingCurve_#7_: -1.7215076372631706e-05 basin_storage_change_Basin_#5_ -0.93248955421523239 low_storage_factor_Basin_#5_ +1 flow_(Basin_#5,_TabulatedRatingCurve_#7)_ = +0
 user_demand_allocated_sum_constraint_UserDemand_#3_: +1 flow_(Basin_#2,_UserDemand_#3)_ -1 user_demand_allocated_(UserDemand_#3,_priority_1)_ = +0
 user_demand_allocated_sum_constraint_UserDemand_#6_: +1 flow_(Basin_#5,_UserDemand_#6)_ -1 user_demand_allocated_(UserDemand_#6,_priority_3)_ = +0
 user_demand_relative_error_constraint_(UserDemand_#3,_priority_1)_: +1 user_demand_allocated_(UserDemand_#3,_priority_1)_ +1.5 user_demand_error_first_(UserDemand_#3,_priority_1)_ >= +1.5
 user_demand_relative_error_constraint_(UserDemand_#6,_priority_3)_: +1 user_demand_allocated_(UserDemand_#6,_priority_3)_ +1 user_demand_error_first_(UserDemand_#6,_priority_3)_ >= +1
 user_demand_return_flow_UserDemand_#3_: +1 flow_(UserDemand_#3,_Basin_#2)_ = +0
 user_demand_return_flow_UserDemand_#6_: +1 flow_(UserDemand_#6,_Basin_#5)_ = +0
 average_flow_unit_error_constraint_priority_1_: -1 user_demand_error_first_(UserDemand_#3,_priority_1)_ +1 average_flow_unit_error_priority_1_ = +0
 average_flow_unit_error_constraint_priority_3_: -1 user_demand_error_first_(UserDemand_#6,_priority_3)_ +1 average_flow_unit_error_priority_3_ = +0
 user_demand_fairness_error_constraint_(UserDemand_#3,_priority_1)_: -1 user_demand_error_first_(UserDemand_#3,_priority_1)_ +1 user_demand_error_second_(UserDemand_#3,_priority_1)_ +1 average_flow_unit_error_priority_1_ >= +0
 user_demand_fairness_error_constraint_(UserDemand_#6,_priority_3)_: -1 user_demand_error_first_(UserDemand_#6,_priority_3)_ +1 user_demand_error_second_(UserDemand_#6,_priority_3)_ +1 average_flow_unit_error_priority_3_ >= +0
bounds
 -265854.08200281806 <= basin_storage_change_Basin_#2_
 -244026.44302182208 <= basin_storage_change_Basin_#5_
 low_storage_factor_Basin_#2_ <= 1
 low_storage_factor_Basin_#5_ <= 1
 flow_(FlowBoundary_#1,_Basin_#2)_ = 2
 flow_(Basin_#2,_UserDemand_#3)_ <= 1.5
 flow_(Basin_#2,_LinearResistance_#4)_ free
 flow_(Basin_#5,_UserDemand_#6)_ <= 1
 flow_(Basin_#5,_TabulatedRatingCurve_#7)_ free
 flow_(TabulatedRatingCurve_#7,_Terminal_#8)_ free
 flow_(UserDemand_#3,_Basin_#2)_ <= 1.5
 flow_(UserDemand_#6,_Basin_#5)_ <= 1
 flow_(LinearResistance_#4,_Basin_#5)_ free
 user_demand_allocated_(UserDemand_#3,_priority_1)_ <= 1.5
 user_demand_allocated_(UserDemand_#6,_priority_3)_ <= 1
 user_demand_error_first_(UserDemand_#3,_priority_1)_ <= 1
 user_demand_error_first_(UserDemand_#6,_priority_3)_ <= 1
 user_demand_error_second_(UserDemand_#3,_priority_1)_ <= 1
 user_demand_error_second_(UserDemand_#6,_priority_3)_ <= 1
 average_flow_unit_error_priority_1_ <= 1
 average_flow_unit_error_priority_3_ <= 1
 flow_change_TabulatedRatingCurve_#7_ = 0
end
