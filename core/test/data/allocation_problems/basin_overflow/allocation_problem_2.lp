\ File written by HiGHS .lp file handler
min
 obj: +1 user_demand_error_second_(UserDemand_#3,_priority_1)_ 
st
 volume_conservation_Basin_#2_: +1 basin_storage_change_Basin_#2_ -1 flow_(FlowBoundary_#1,_Basin_#2)_ +1 flow_(Basin_#2,_UserDemand_#3)_ -1 flow_(UserDemand_#3,_Basin_#2)_ = +0
 user_demand_allocated_sum_constraint_UserDemand_#3_: +1 flow_(Basin_#2,_UserDemand_#3)_ -1 user_demand_allocated_(UserDemand_#3,_priority_1)_ = +0
 user_demand_relative_error_constraint_(UserDemand_#3,_priority_1)_: +1 user_demand_allocated_(UserDemand_#3,_priority_1)_ +0.110580204778157 user_demand_error_first_(UserDemand_#3,_priority_1)_ -1 user_demand_relative_error_slack_(UserDemand_#3,_priority_1)_ = +0.110580204778157
 user_demand_return_flow_UserDemand_#3_: +1 flow_(UserDemand_#3,_Basin_#2)_ = +0
 average_flow_unit_error_constraint_priority_1_: -1 user_demand_error_first_(UserDemand_#3,_priority_1)_ +1 average_flow_unit_error_priority_1_ = +0
 user_demand_fairness_error_constraint_(UserDemand_#3,_priority_1)_: -1 user_demand_error_first_(UserDemand_#3,_priority_1)_ +1 user_demand_error_second_(UserDemand_#3,_priority_1)_ -1 user_demand_fairness_error_slack_(UserDemand_#3,_priority_1)_ +1 average_flow_unit_error_priority_1_ = +0
bounds
 -1.8293515358361774 <= basin_storage_change_Basin_#2_
 low_storage_factor_Basin_#2_ <= 1
 flow_(FlowBoundary_#1,_Basin_#2)_ = 1.10580204778157
 flow_(Basin_#2,_UserDemand_#3)_ <= 0.110580204778157
 flow_(UserDemand_#3,_Basin_#2)_ <= 0.110580204778157
 user_demand_allocated_(UserDemand_#3,_priority_1)_ <= 0.110580204778157
 user_demand_error_first_(UserDemand_#3,_priority_1)_ <= 1
 user_demand_error_second_(UserDemand_#3,_priority_1)_ <= 1
 average_flow_unit_error_priority_1_ <= 1
end
