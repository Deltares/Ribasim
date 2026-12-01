minimize
obj: 20 flow_(LinearResistance_#2,_Basin_#3)_
subject to
c1: -1 low_storage_factor_Basin_#1_ - 1 low_storage_factor_Basin_#3_ <= -2
c2: 1 flow_demand_error_LinearResistance_#2,1,first_ <= 1
c3: 1 flow_demand_error_LinearResistance_#2,1,second_ <= 0
flow_conservation_linear_resistance_LinearResistance_#2_: 1 flow_(Basin_#1,_LinearResistance_#2)_ - 1 flow_(LinearResistance_#2,_Basin_#3)_ = 0
volume_conservation_Basin_#1_: 1 basin_storage_change_Basin_#1_ + 1 flow_(Basin_#1,_LinearResistance_#2)_ = 0
volume_conservation_Basin_#3_: 1 basin_storage_change_Basin_#3_ - 1 flow_(LinearResistance_#2,_Basin_#3)_ = 0
linear_resistance_constraint_LinearResistance_#2_: -32.4 basin_storage_change_Basin_#1_ + 32.4 basin_storage_change_Basin_#3_ + 1 flow_(Basin_#1,_LinearResistance_#2)_ = 0
flow_demand_allocated_sum_constraint_LinearResistance_#2_: 1 flow_(Basin_#1,_LinearResistance_#2)_ - 1 flow_demand_allocated_LinearResistance_#2,1_ - 1 flow_demand_extra_LinearResistance_#2_ = 0
flow_demand_relative_error_constraint_LinearResistance_#2,1_: 1 flow_demand_allocated_LinearResistance_#2,1_ + 86.4 flow_demand_error_LinearResistance_#2,1,first_ - 1 flow_demand_relative_error_slack_LinearResistance_#2,1_ = 86.4
average_flow_unit_error_constraint_1_: -1 flow_demand_error_LinearResistance_#2,1,first_ + 1 average_flow_unit_error_1_ = 0
flow_demand_fairness_error_constraint_LinearResistance_#2,1_: -1 flow_demand_error_LinearResistance_#2,1,first_ + 1 flow_demand_error_LinearResistance_#2,1,second_ + 1 average_flow_unit_error_1_ - 1 flow_demand_fairness_error_slack_LinearResistance_#2,1_ = 0
Bounds
basin_storage_change_Basin_#1_ >= -1.3333333333333333
basin_storage_change_Basin_#3_ >= -1.3333333333333333
0 <= low_storage_factor_Basin_#1_ <= 1
0 <= low_storage_factor_Basin_#3_ <= 1
flow_(Basin_#1,_LinearResistance_#2)_ free
flow_(LinearResistance_#2,_Basin_#3)_ free
-infinity <= flow_demand_allocated_LinearResistance_#2,1_ <= 86.4
flow_demand_extra_LinearResistance_#2_ >= 0
0 <= flow_demand_error_LinearResistance_#2,1,first_ <= 1
0 <= flow_demand_error_LinearResistance_#2,1,second_ <= 1
flow_demand_relative_error_slack_LinearResistance_#2,1_ >= 0
0 <= average_flow_unit_error_1_ <= 1
flow_demand_fairness_error_slack_LinearResistance_#2,1_ >= 0
End
