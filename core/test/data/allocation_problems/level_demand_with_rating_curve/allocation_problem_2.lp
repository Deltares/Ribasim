\ File written by HiGHS .lp file handler
min
 obj: +1 flow_change_TabulatedRatingCurve_#2_ 
st
 volume_conservation_Basin_#1_: +1 basin_storage_change_Basin_#1_ +32400 flow_(Basin_#1,_TabulatedRatingCurve_#2)_ = +0
 flow_conservation_tabulated_rating_curve_TabulatedRatingCurve_#2_: +1 flow_(Basin_#1,_TabulatedRatingCurve_#2)_ -1 flow_(TabulatedRatingCurve_#2,_Terminal_#3)_ = +0
 tabulated_rating_curve_capacity_constraint_TabulatedRatingCurve_#2_: -8.9838323257652236e-08 basin_storage_change_Basin_#1_ +1 flow_(Basin_#1,_TabulatedRatingCurve_#2)_ <= +0.0001990321127562043
 storage_constraint_lower_(Basin_#1,_priority_1)_: +1 basin_storage_change_Basin_#1_ +1 level_demand_error_lower_first_(Basin_#1,_priority_1)_ >= -1989.2360333823153
 storage_constraint_upper_(Basin_#1,_priority_1)_: -1 basin_storage_change_Basin_#1_ +1 level_demand_error_upper_first_(Basin_#1,_priority_1)_ >= +989.23603338231533
 average_storage_unit_error_constraint_(priority_1,_lower)_: -1 level_demand_error_lower_first_(Basin_#1,_priority_1)_ +1 average_storage_unit_error_lower_priority_1_ = +0
 average_storage_unit_error_constraint_(priority_1,_upper)_: -1 level_demand_error_upper_first_(Basin_#1,_priority_1)_ +1 average_storage_unit_error_upper_priority_1_ = +0
 level_demand_fairness_error_constraint_(Basin_#1,_priority_1,_lower)_: -1 level_demand_error_lower_first_(Basin_#1,_priority_1)_ +1 level_demand_error_lower_second_(Basin_#1,_priority_1)_ +1 average_storage_unit_error_lower_priority_1_ >= +0
 level_demand_fairness_error_constraint_(Basin_#1,_priority_1,_upper)_: -1 level_demand_error_upper_first_(Basin_#1,_priority_1)_ +1 level_demand_error_upper_second_(Basin_#1,_priority_1)_ +1 average_storage_unit_error_upper_priority_1_ >= +0
 flow_change_constraint_(TabulatedRatingCurve_#2,_sign_minus_1)_: +1 flow_(Basin_#1,_TabulatedRatingCurve_#2)_ +1 flow_change_TabulatedRatingCurve_#2_ >= +0.00019903186589968961
 flow_change_constraint_(TabulatedRatingCurve_#2,_sign_1)_: -1 flow_(Basin_#1,_TabulatedRatingCurve_#2)_ +1 flow_change_TabulatedRatingCurve_#2_ >= -0.00019903186589968961
bounds
 -4989.2360333823153 <= basin_storage_change_Basin_#1_
 low_storage_factor_Basin_#1_ <= 1
end
