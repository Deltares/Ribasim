\ File written by HiGHS .lp file handler
min
 obj: +1 user_demand_error_second_(UserDemand_#3,_priority_2)_ 
st
 junction_outflow_(Junction_#2,_Junction_#5)_: -1 flow_(FlowBoundary_#1,_Junction_#2)_ +1 flow_(Junction_#2,_UserDemand_#3)_ +1 flow_(Junction_#2,_Junction_#5)_ = +0
 junction_outflow_(Junction_#5,_Terminal_#9)_: -1 flow_(Junction_#2,_Junction_#5)_ +1 flow_(Junction_#5,_UserDemand_#6)_ +1 flow_(Junction_#5,_Terminal_#9)_ = +0
 user_demand_allocated_sum_constraint_UserDemand_#3_: +1 flow_(Junction_#2,_UserDemand_#3)_ -1 user_demand_allocated_(UserDemand_#3,_priority_2)_ = +0
 user_demand_allocated_sum_constraint_UserDemand_#6_: +1 flow_(Junction_#5,_UserDemand_#6)_ -1 user_demand_allocated_(UserDemand_#6,_priority_1)_ = +0
 user_demand_relative_error_constraint_(UserDemand_#3,_priority_2)_: +1 user_demand_allocated_(UserDemand_#3,_priority_2)_ +1 user_demand_error_first_(UserDemand_#3,_priority_2)_ -1 user_demand_relative_error_slack_(UserDemand_#3,_priority_2)_ = +1
 user_demand_relative_error_constraint_(UserDemand_#6,_priority_1)_: +1 user_demand_allocated_(UserDemand_#6,_priority_1)_ +1 user_demand_error_first_(UserDemand_#6,_priority_1)_ -1 user_demand_relative_error_slack_(UserDemand_#6,_priority_1)_ = +1
 user_demand_return_flow_UserDemand_#3_: +1 flow_(UserDemand_#3,_Terminal_#4)_ = +0
 user_demand_return_flow_UserDemand_#6_: +1 flow_(UserDemand_#6,_Terminal_#7)_ = +0
 average_flow_unit_error_constraint_priority_1_: -1 user_demand_error_first_(UserDemand_#6,_priority_1)_ +1 average_flow_unit_error_priority_1_ = +0
 average_flow_unit_error_constraint_priority_2_: -1 user_demand_error_first_(UserDemand_#3,_priority_2)_ +1 average_flow_unit_error_priority_2_ = +0
 user_demand_fairness_error_constraint_(UserDemand_#3,_priority_2)_: -1 user_demand_error_first_(UserDemand_#3,_priority_2)_ +1 user_demand_error_second_(UserDemand_#3,_priority_2)_ -1 user_demand_fairness_error_slack_(UserDemand_#3,_priority_2)_ +1 average_flow_unit_error_priority_2_ = +0
 user_demand_fairness_error_constraint_(UserDemand_#6,_priority_1)_: -1 user_demand_error_first_(UserDemand_#6,_priority_1)_ +1 user_demand_error_second_(UserDemand_#6,_priority_1)_ -1 user_demand_fairness_error_slack_(UserDemand_#6,_priority_1)_ +1 average_flow_unit_error_priority_1_ = +0
bounds
 flow_(FlowBoundary_#1,_Junction_#2)_ = 1
 flow_(Junction_#2,_UserDemand_#3)_ <= 1
 flow_(UserDemand_#3,_Terminal_#4)_ <= 1
 flow_(Junction_#5,_UserDemand_#6)_ <= 1
 flow_(UserDemand_#6,_Terminal_#7)_ <= 1
 user_demand_allocated_(UserDemand_#3,_priority_2)_ <= 1
 user_demand_allocated_(UserDemand_#6,_priority_1)_ <= 1
 user_demand_error_first_(UserDemand_#3,_priority_2)_ <= 1
 user_demand_error_first_(UserDemand_#6,_priority_1)_ <= 1
 user_demand_error_second_(UserDemand_#3,_priority_2)_ <= 1
 user_demand_error_second_(UserDemand_#6,_priority_1)_ <= 1
 average_flow_unit_error_priority_1_ <= 1
 average_flow_unit_error_priority_2_ <= 1
end
