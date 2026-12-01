minimize
obj: 1 flow_change_Pump_#4_ + 1.0014285714285713 flow_change_Pump_#6_ + 1.002857142857143 flow_change_Pump_#9_ + 1.0042857142857142 flow_change_Pump_#11_ + 1.0057142857142858 flow_change_Pump_#16_ + 1.0071428571428571 flow_change_Outlet_#3_ + 1.0085714285714287 flow_change_Outlet_#8_ + 1.01 flow_change_Outlet_#21_
subject to
c1: -1 low_storage_factor_Basin_#2_ - 1 low_storage_factor_Basin_#5_ - 1 low_storage_factor_Basin_#7_ - 1 low_storage_factor_Basin_#10_ <= -4
c2: 1 level_demand_error_Basin_#2,1,lower,first_ + 1 level_demand_error_Basin_#2,1,upper,first_ + 1 level_demand_error_Basin_#5,1,lower,first_ + 1 level_demand_error_Basin_#5,1,upper,first_ + 1 level_demand_error_Basin_#7,1,lower,first_ + 1 level_demand_error_Basin_#7,1,upper,first_ + 1 level_demand_error_Basin_#10,1,lower,first_ + 1 level_demand_error_Basin_#10,1,upper,first_ <= 0
c3: 1 level_demand_error_Basin_#2,1,lower,second_ + 1 level_demand_error_Basin_#2,1,upper,second_ + 1 level_demand_error_Basin_#5,1,lower,second_ + 1 level_demand_error_Basin_#5,1,upper,second_ + 1 level_demand_error_Basin_#7,1,lower,second_ + 1 level_demand_error_Basin_#7,1,upper,second_ + 1 level_demand_error_Basin_#10,1,lower,second_ + 1 level_demand_error_Basin_#10,1,upper,second_ <= 0
c4: 0.3333333333333333 user_demand_error_UserDemand_#12,3,first_ + 0.3333333333333333 secondary_network_error_(Pump_#6,_Basin_#13),3,first_ + 0.3333333333333333 secondary_network_error_(Pump_#11,_Basin_#15),3,first_ <= 0
c5: 1 user_demand_error_UserDemand_#12,3,second_ + 1 secondary_network_error_(Pump_#6,_Basin_#13),3,second_ + 1 secondary_network_error_(Pump_#11,_Basin_#15),3,second_ <= 0
c6: 1 flow_(Outlet_#3,_Basin_#13)_ + 1 flow_(Outlet_#8,_Basin_#15)_ <= 0
flow_conservation_pump_Pump_#4_: 1 flow_(Basin_#2,_Pump_#4)_ - 1 flow_(Pump_#4,_Basin_#5)_ = 0
flow_conservation_pump_Pump_#6_: 1 flow_(Basin_#5,_Pump_#6)_ - 1 flow_(Pump_#6,_Basin_#13)_ = 0
flow_conservation_pump_Pump_#9_: 1 flow_(Basin_#7,_Pump_#9)_ - 1 flow_(Pump_#9,_Basin_#10)_ = 0
flow_conservation_pump_Pump_#11_: 1 flow_(Basin_#10,_Pump_#11)_ - 1 flow_(Pump_#11,_Basin_#15)_ = 0
flow_conservation_pump_Pump_#16_: 1 flow_(Basin_#5,_Pump_#16)_ - 1 flow_(Pump_#16,_Basin_#7)_ = 0
flow_conservation_outlet_Outlet_#3_: 1 flow_(Basin_#2,_Outlet_#3)_ - 1 flow_(Outlet_#3,_Basin_#13)_ = 0
flow_conservation_outlet_Outlet_#8_: 1 flow_(Basin_#7,_Outlet_#8)_ - 1 flow_(Outlet_#8,_Basin_#15)_ = 0
flow_conservation_outlet_Outlet_#21_: 1 flow_(Basin_#10,_Outlet_#21)_ - 1 flow_(Outlet_#21,_Terminal_#22)_ = 0
volume_conservation_Basin_#2_: 1 basin_storage_change_Basin_#2_ - 1 flow_(FlowBoundary_#1,_Basin_#2)_ + 1 flow_(Basin_#2,_Outlet_#3)_ + 1 flow_(Basin_#2,_Pump_#4)_ = 0
volume_conservation_Basin_#5_: 1 basin_storage_change_Basin_#5_ - 1 flow_(Pump_#4,_Basin_#5)_ + 1 flow_(Basin_#5,_Pump_#6)_ + 1 flow_(Basin_#5,_Pump_#16)_ = 0
volume_conservation_Basin_#7_: 1 basin_storage_change_Basin_#7_ - 1 flow_(Pump_#16,_Basin_#7)_ + 1 flow_(Basin_#7,_Outlet_#8)_ + 1 flow_(Basin_#7,_Pump_#9)_ = 0
volume_conservation_Basin_#10_: 1 basin_storage_change_Basin_#10_ - 1 flow_(Pump_#9,_Basin_#10)_ + 1 flow_(Basin_#10,_Pump_#11)_ + 1 flow_(Basin_#10,_UserDemand_#12)_ - 1 flow_(UserDemand_#12,_Basin_#10)_ + 1 flow_(Basin_#10,_Outlet_#21)_ = 0
user_demand_allocated_sum_constraint_UserDemand_#12_: 1 flow_(Basin_#10,_UserDemand_#12)_ - 1 user_demand_allocated_UserDemand_#12,3_ = 0
user_demand_relative_error_constraint_UserDemand_#12,3_: 1 user_demand_allocated_UserDemand_#12,3_ + 0.01944 user_demand_error_UserDemand_#12,3,first_ - 1 user_demand_relative_error_slack_UserDemand_#12,3_ = 0.01944
user_demand_return_flow_UserDemand_#12_: 1 flow_(UserDemand_#12,_Basin_#10)_ = 0
storage_constraint_lower_Basin_#2,1_: 1 basin_storage_change_Basin_#2_ + 1 level_demand_error_Basin_#2,1,lower,first_ - 1 storage_slack_lower_Basin_#2,1_ = 0
storage_constraint_lower_Basin_#5,1_: 1 basin_storage_change_Basin_#5_ + 1 level_demand_error_Basin_#5,1,lower,first_ - 1 storage_slack_lower_Basin_#5,1_ = 0
storage_constraint_lower_Basin_#7,1_: 1 basin_storage_change_Basin_#7_ + 1 level_demand_error_Basin_#7,1,lower,first_ - 1 storage_slack_lower_Basin_#7,1_ = 0
storage_constraint_lower_Basin_#10,1_: 1 basin_storage_change_Basin_#10_ + 1 level_demand_error_Basin_#10,1,lower,first_ - 1 storage_slack_lower_Basin_#10,1_ = 0
storage_constraint_upper_Basin_#2,1_: -1 basin_storage_change_Basin_#2_ + 1 level_demand_error_Basin_#2,1,upper,first_ - 1 storage_slack_upper_Basin_#2,1_ = -0.10000000000000014
storage_constraint_upper_Basin_#5,1_: -1 basin_storage_change_Basin_#5_ + 1 level_demand_error_Basin_#5,1,upper,first_ - 1 storage_slack_upper_Basin_#5,1_ = -0.10000000000000014
storage_constraint_upper_Basin_#7,1_: -1 basin_storage_change_Basin_#7_ + 1 level_demand_error_Basin_#7,1,upper,first_ - 1 storage_slack_upper_Basin_#7,1_ = -0.10000000000000014
storage_constraint_upper_Basin_#10,1_: -1 basin_storage_change_Basin_#10_ + 1 level_demand_error_Basin_#10,1,upper,first_ - 1 storage_slack_upper_Basin_#10,1_ = -0.10000000000000014
secondary_network_allocated_sum_constraint_(Outlet_#3,_Basin_#13)_: 1 flow_(Outlet_#3,_Basin_#13)_ - 1 secondary_network_allocated_(Outlet_#3,_Basin_#13),2_ - 1 secondary_network_allocated_(Outlet_#3,_Basin_#13),3_ = 0
secondary_network_allocated_sum_constraint_(Pump_#6,_Basin_#13)_: 1 flow_(Pump_#6,_Basin_#13)_ - 1 secondary_network_allocated_(Pump_#6,_Basin_#13),2_ - 1 secondary_network_allocated_(Pump_#6,_Basin_#13),3_ = 0
secondary_network_allocated_sum_constraint_(Outlet_#8,_Basin_#15)_: 1 flow_(Outlet_#8,_Basin_#15)_ - 1 secondary_network_allocated_(Outlet_#8,_Basin_#15),2_ - 1 secondary_network_allocated_(Outlet_#8,_Basin_#15),3_ = 0
secondary_network_allocated_sum_constraint_(Pump_#11,_Basin_#15)_: 1 flow_(Pump_#11,_Basin_#15)_ - 1 secondary_network_allocated_(Pump_#11,_Basin_#15),2_ - 1 secondary_network_allocated_(Pump_#11,_Basin_#15),3_ = 0
secondary_network_relative_error_constraint_(Outlet_#3,_Basin_#13),2_: 1 secondary_network_allocated_(Outlet_#3,_Basin_#13),2_ - 1 secondary_network_relative_error_slack_(Outlet_#3,_Basin_#13),2_ = 0
secondary_network_relative_error_constraint_(Outlet_#3,_Basin_#13),3_: 1 secondary_network_allocated_(Outlet_#3,_Basin_#13),3_ - 1 secondary_network_relative_error_slack_(Outlet_#3,_Basin_#13),3_ = 0
secondary_network_relative_error_constraint_(Pump_#6,_Basin_#13),2_: 1 secondary_network_allocated_(Pump_#6,_Basin_#13),2_ - 1 secondary_network_relative_error_slack_(Pump_#6,_Basin_#13),2_ = 0
secondary_network_relative_error_constraint_(Pump_#6,_Basin_#13),3_: 1 secondary_network_allocated_(Pump_#6,_Basin_#13),3_ + 0.01944 secondary_network_error_(Pump_#6,_Basin_#13),3,first_ - 1 secondary_network_relative_error_slack_(Pump_#6,_Basin_#13),3_ = 0.01944
secondary_network_relative_error_constraint_(Outlet_#8,_Basin_#15),2_: 1 secondary_network_allocated_(Outlet_#8,_Basin_#15),2_ - 1 secondary_network_relative_error_slack_(Outlet_#8,_Basin_#15),2_ = 0
secondary_network_relative_error_constraint_(Outlet_#8,_Basin_#15),3_: 1 secondary_network_allocated_(Outlet_#8,_Basin_#15),3_ - 1 secondary_network_relative_error_slack_(Outlet_#8,_Basin_#15),3_ = 0
secondary_network_relative_error_constraint_(Pump_#11,_Basin_#15),2_: 1 secondary_network_allocated_(Pump_#11,_Basin_#15),2_ - 1 secondary_network_relative_error_slack_(Pump_#11,_Basin_#15),2_ = 0
secondary_network_relative_error_constraint_(Pump_#11,_Basin_#15),3_: 1 secondary_network_allocated_(Pump_#11,_Basin_#15),3_ + 0.01944 secondary_network_error_(Pump_#11,_Basin_#15),3,first_ - 1 secondary_network_relative_error_slack_(Pump_#11,_Basin_#15),3_ = 0.01944
average_flow_unit_error_constraint_2_: 1 average_flow_unit_error_2_ = 0
average_flow_unit_error_constraint_3_: -0.3333333333333333 user_demand_error_UserDemand_#12,3,first_ - 0.3333333333333333 secondary_network_error_(Pump_#6,_Basin_#13),3,first_ - 0.3333333333333333 secondary_network_error_(Pump_#11,_Basin_#15),3,first_ + 1 average_flow_unit_error_3_ = 0
user_demand_fairness_error_constraint_UserDemand_#12,3_: -1 user_demand_error_UserDemand_#12,3,first_ + 1 user_demand_error_UserDemand_#12,3,second_ + 1 average_flow_unit_error_3_ - 1 user_demand_fairness_error_slack_UserDemand_#12,3_ = 0
secondary_network_demand_fairness_error_constraint_(Outlet_#3,_Basin_#13),2_: -1 secondary_network_error_(Outlet_#3,_Basin_#13),2,first_ + 1 secondary_network_error_(Outlet_#3,_Basin_#13),2,second_ + 1 average_flow_unit_error_2_ - 1 secondary_network_demand_fairness_error_slack_(Outlet_#3,_Basin_#13),2_ = 0
secondary_network_demand_fairness_error_constraint_(Outlet_#3,_Basin_#13),3_: -1 secondary_network_error_(Outlet_#3,_Basin_#13),3,first_ + 1 secondary_network_error_(Outlet_#3,_Basin_#13),3,second_ + 1 average_flow_unit_error_3_ - 1 secondary_network_demand_fairness_error_slack_(Outlet_#3,_Basin_#13),3_ = 0
secondary_network_demand_fairness_error_constraint_(Pump_#6,_Basin_#13),2_: -1 secondary_network_error_(Pump_#6,_Basin_#13),2,first_ + 1 secondary_network_error_(Pump_#6,_Basin_#13),2,second_ + 1 average_flow_unit_error_2_ - 1 secondary_network_demand_fairness_error_slack_(Pump_#6,_Basin_#13),2_ = 0
secondary_network_demand_fairness_error_constraint_(Pump_#6,_Basin_#13),3_: -1 secondary_network_error_(Pump_#6,_Basin_#13),3,first_ + 1 secondary_network_error_(Pump_#6,_Basin_#13),3,second_ + 1 average_flow_unit_error_3_ - 1 secondary_network_demand_fairness_error_slack_(Pump_#6,_Basin_#13),3_ = 0
secondary_network_demand_fairness_error_constraint_(Outlet_#8,_Basin_#15),2_: -1 secondary_network_error_(Outlet_#8,_Basin_#15),2,first_ + 1 secondary_network_error_(Outlet_#8,_Basin_#15),2,second_ + 1 average_flow_unit_error_2_ - 1 secondary_network_demand_fairness_error_slack_(Outlet_#8,_Basin_#15),2_ = 0
secondary_network_demand_fairness_error_constraint_(Outlet_#8,_Basin_#15),3_: -1 secondary_network_error_(Outlet_#8,_Basin_#15),3,first_ + 1 secondary_network_error_(Outlet_#8,_Basin_#15),3,second_ + 1 average_flow_unit_error_3_ - 1 secondary_network_demand_fairness_error_slack_(Outlet_#8,_Basin_#15),3_ = 0
secondary_network_demand_fairness_error_constraint_(Pump_#11,_Basin_#15),2_: -1 secondary_network_error_(Pump_#11,_Basin_#15),2,first_ + 1 secondary_network_error_(Pump_#11,_Basin_#15),2,second_ + 1 average_flow_unit_error_2_ - 1 secondary_network_demand_fairness_error_slack_(Pump_#11,_Basin_#15),2_ = 0
secondary_network_demand_fairness_error_constraint_(Pump_#11,_Basin_#15),3_: -1 secondary_network_error_(Pump_#11,_Basin_#15),3,first_ + 1 secondary_network_error_(Pump_#11,_Basin_#15),3,second_ + 1 average_flow_unit_error_3_ - 1 secondary_network_demand_fairness_error_slack_(Pump_#11,_Basin_#15),3_ = 0
average_storage_unit_error_constraint_1,upper_: -1 level_demand_error_Basin_#2,1,upper,first_ - 1 level_demand_error_Basin_#5,1,upper,first_ - 1 level_demand_error_Basin_#7,1,upper,first_ - 1 level_demand_error_Basin_#10,1,upper,first_ + 4 average_storage_unit_error_1,upper_ = 0
average_storage_unit_error_constraint_1,lower_: -1 level_demand_error_Basin_#2,1,lower,first_ - 1 level_demand_error_Basin_#5,1,lower,first_ - 1 level_demand_error_Basin_#7,1,lower,first_ - 1 level_demand_error_Basin_#10,1,lower,first_ + 4 average_storage_unit_error_1,lower_ = 0
level_demand_fairness_error_constraint_Basin_#2,1,lower_: -1 level_demand_error_Basin_#2,1,lower,first_ + 1 level_demand_error_Basin_#2,1,lower,second_ + 1 average_storage_unit_error_1,lower_ - 1 level_demand_fairness_error_slack_Basin_#2,1,lower_ = 0
level_demand_fairness_error_constraint_Basin_#2,1,upper_: -1 level_demand_error_Basin_#2,1,upper,first_ + 1 level_demand_error_Basin_#2,1,upper,second_ + 1 average_storage_unit_error_1,upper_ - 1 level_demand_fairness_error_slack_Basin_#2,1,upper_ = 0
level_demand_fairness_error_constraint_Basin_#5,1,lower_: -1 level_demand_error_Basin_#5,1,lower,first_ + 1 level_demand_error_Basin_#5,1,lower,second_ + 1 average_storage_unit_error_1,lower_ - 1 level_demand_fairness_error_slack_Basin_#5,1,lower_ = 0
level_demand_fairness_error_constraint_Basin_#5,1,upper_: -1 level_demand_error_Basin_#5,1,upper,first_ + 1 level_demand_error_Basin_#5,1,upper,second_ + 1 average_storage_unit_error_1,upper_ - 1 level_demand_fairness_error_slack_Basin_#5,1,upper_ = 0
level_demand_fairness_error_constraint_Basin_#7,1,lower_: -1 level_demand_error_Basin_#7,1,lower,first_ + 1 level_demand_error_Basin_#7,1,lower,second_ + 1 average_storage_unit_error_1,lower_ - 1 level_demand_fairness_error_slack_Basin_#7,1,lower_ = 0
level_demand_fairness_error_constraint_Basin_#7,1,upper_: -1 level_demand_error_Basin_#7,1,upper,first_ + 1 level_demand_error_Basin_#7,1,upper,second_ + 1 average_storage_unit_error_1,upper_ - 1 level_demand_fairness_error_slack_Basin_#7,1,upper_ = 0
level_demand_fairness_error_constraint_Basin_#10,1,lower_: -1 level_demand_error_Basin_#10,1,lower,first_ + 1 level_demand_error_Basin_#10,1,lower,second_ + 1 average_storage_unit_error_1,lower_ - 1 level_demand_fairness_error_slack_Basin_#10,1,lower_ = 0
level_demand_fairness_error_constraint_Basin_#10,1,upper_: -1 level_demand_error_Basin_#10,1,upper,first_ + 1 level_demand_error_Basin_#10,1,upper,second_ + 1 average_storage_unit_error_1,upper_ - 1 level_demand_fairness_error_slack_Basin_#10,1,upper_ = 0
flow_change_constraint_Pump_#4,_1_: 1 flow_(Basin_#2,_Pump_#4)_ + 1 flow_change_Pump_#4_ - 1 flow_change_slack_Pump_#4,_1_ = 0.05832
flow_change_constraint_Pump_#6,_1_: 1 flow_(Basin_#5,_Pump_#6)_ + 1 flow_change_Pump_#6_ - 1 flow_change_slack_Pump_#6,_1_ = 0.019440000000000002
flow_change_constraint_Pump_#9,_1_: 1 flow_(Basin_#7,_Pump_#9)_ + 1 flow_change_Pump_#9_ - 1 flow_change_slack_Pump_#9,_1_ = 0.038880000000000005
flow_change_constraint_Pump_#11,_1_: 1 flow_(Basin_#10,_Pump_#11)_ + 1 flow_change_Pump_#11_ - 1 flow_change_slack_Pump_#11,_1_ = 0.019440000000000002
flow_change_constraint_Pump_#16,_1_: 1 flow_(Basin_#5,_Pump_#16)_ + 1 flow_change_Pump_#16_ - 1 flow_change_slack_Pump_#16,_1_ = 0.03888
flow_change_constraint_Outlet_#3,_1_: 1 flow_(Basin_#2,_Outlet_#3)_ + 1 flow_change_Outlet_#3_ - 1 flow_change_slack_Outlet_#3,_1_ = 0
flow_change_constraint_Outlet_#8,_1_: 1 flow_(Basin_#7,_Outlet_#8)_ + 1 flow_change_Outlet_#8_ - 1 flow_change_slack_Outlet_#8,_1_ = 0
flow_change_constraint_Outlet_#21,_1_: 1 flow_(Basin_#10,_Outlet_#21)_ + 1 flow_change_Outlet_#21_ - 1 flow_change_slack_Outlet_#21,_1_ = 0
flow_change_constraint_Pump_#4,1_: -1 flow_(Basin_#2,_Pump_#4)_ + 1 flow_change_Pump_#4_ - 1 flow_change_slack_Pump_#4,1_ = -0.05832
flow_change_constraint_Pump_#6,1_: -1 flow_(Basin_#5,_Pump_#6)_ + 1 flow_change_Pump_#6_ - 1 flow_change_slack_Pump_#6,1_ = -0.019440000000000002
flow_change_constraint_Pump_#9,1_: -1 flow_(Basin_#7,_Pump_#9)_ + 1 flow_change_Pump_#9_ - 1 flow_change_slack_Pump_#9,1_ = -0.038880000000000005
flow_change_constraint_Pump_#11,1_: -1 flow_(Basin_#10,_Pump_#11)_ + 1 flow_change_Pump_#11_ - 1 flow_change_slack_Pump_#11,1_ = -0.019440000000000002
flow_change_constraint_Pump_#16,1_: -1 flow_(Basin_#5,_Pump_#16)_ + 1 flow_change_Pump_#16_ - 1 flow_change_slack_Pump_#16,1_ = -0.03888
flow_change_constraint_Outlet_#3,1_: -1 flow_(Basin_#2,_Outlet_#3)_ + 1 flow_change_Outlet_#3_ - 1 flow_change_slack_Outlet_#3,1_ = 0
flow_change_constraint_Outlet_#8,1_: -1 flow_(Basin_#7,_Outlet_#8)_ + 1 flow_change_Outlet_#8_ - 1 flow_change_slack_Outlet_#8,1_ = 0
flow_change_constraint_Outlet_#21,1_: -1 flow_(Basin_#10,_Outlet_#21)_ + 1 flow_change_Outlet_#21_ - 1 flow_change_slack_Outlet_#21,1_ = 0
Bounds
basin_storage_change_Basin_#2_ >= -1
basin_storage_change_Basin_#5_ >= -1
basin_storage_change_Basin_#7_ >= -1
basin_storage_change_Basin_#10_ >= -1
0 <= low_storage_factor_Basin_#2_ <= 1
0 <= low_storage_factor_Basin_#5_ <= 1
0 <= low_storage_factor_Basin_#7_ <= 1
0 <= low_storage_factor_Basin_#10_ <= 1
flow_(FlowBoundary_#1,_Basin_#2)_ = 0.05832
flow_(Basin_#2,_Outlet_#3)_ = 0
0 <= flow_(Basin_#2,_Pump_#4)_ <= 0.648
0 <= flow_(Pump_#4,_Basin_#5)_ <= 0.648
0 <= flow_(Basin_#5,_Pump_#6)_ <= 0.648
0 <= flow_(Basin_#5,_Pump_#16)_ <= 0.648
0 <= flow_(Pump_#16,_Basin_#7)_ <= 0.648
flow_(Basin_#7,_Outlet_#8)_ = 0
0 <= flow_(Basin_#7,_Pump_#9)_ <= 0.648
0 <= flow_(Pump_#9,_Basin_#10)_ <= 0.648
0 <= flow_(Basin_#10,_Pump_#11)_ <= 0.648
0 <= flow_(Basin_#10,_UserDemand_#12)_ <= 0.01944
0 <= flow_(UserDemand_#12,_Basin_#10)_ <= 0.01944
0 <= flow_(Basin_#10,_Outlet_#21)_ <= 0.648
0 <= flow_(Outlet_#21,_Terminal_#22)_ <= 0.648
flow_(Outlet_#3,_Basin_#13)_ = 0
0 <= flow_(Pump_#6,_Basin_#13)_ <= 0.648
flow_(Outlet_#8,_Basin_#15)_ = 0
0 <= flow_(Pump_#11,_Basin_#15)_ <= 0.648
0 <= user_demand_allocated_UserDemand_#12,3_ <= 0.01944
0 <= user_demand_error_UserDemand_#12,3,first_ <= 1
0 <= user_demand_error_UserDemand_#12,3,second_ <= 1
user_demand_relative_error_slack_UserDemand_#12,3_ >= 0
level_demand_error_Basin_#2,1,lower,first_ >= 0
level_demand_error_Basin_#2,1,lower,second_ >= 0
level_demand_error_Basin_#2,1,upper,first_ >= 0
level_demand_error_Basin_#2,1,upper,second_ >= 0
level_demand_error_Basin_#5,1,lower,first_ >= 0
level_demand_error_Basin_#5,1,lower,second_ >= 0
level_demand_error_Basin_#5,1,upper,first_ >= 0
level_demand_error_Basin_#5,1,upper,second_ >= 0
level_demand_error_Basin_#7,1,lower,first_ >= 0
level_demand_error_Basin_#7,1,lower,second_ >= 0
level_demand_error_Basin_#7,1,upper,first_ >= 0
level_demand_error_Basin_#7,1,upper,second_ >= 0
level_demand_error_Basin_#10,1,lower,first_ >= 0
level_demand_error_Basin_#10,1,lower,second_ >= 0
level_demand_error_Basin_#10,1,upper,first_ >= 0
level_demand_error_Basin_#10,1,upper,second_ >= 0
storage_slack_lower_Basin_#2,1_ >= 0
storage_slack_lower_Basin_#5,1_ >= 0
storage_slack_lower_Basin_#7,1_ >= 0
storage_slack_lower_Basin_#10,1_ >= 0
storage_slack_upper_Basin_#2,1_ >= 0
storage_slack_upper_Basin_#5,1_ >= 0
storage_slack_upper_Basin_#7,1_ >= 0
storage_slack_upper_Basin_#10,1_ >= 0
secondary_network_allocated_(Outlet_#3,_Basin_#13),2_ = 0
secondary_network_allocated_(Outlet_#3,_Basin_#13),3_ = 0
secondary_network_allocated_(Pump_#6,_Basin_#13),2_ = 0
0 <= secondary_network_allocated_(Pump_#6,_Basin_#13),3_ <= 0.01944
secondary_network_allocated_(Outlet_#8,_Basin_#15),2_ = 0
secondary_network_allocated_(Outlet_#8,_Basin_#15),3_ = 0
secondary_network_allocated_(Pump_#11,_Basin_#15),2_ = 0
0 <= secondary_network_allocated_(Pump_#11,_Basin_#15),3_ <= 0.01944
0 <= secondary_network_error_(Outlet_#3,_Basin_#13),2,first_ <= 1
0 <= secondary_network_error_(Outlet_#3,_Basin_#13),2,second_ <= 1
0 <= secondary_network_error_(Outlet_#3,_Basin_#13),3,first_ <= 1
0 <= secondary_network_error_(Outlet_#3,_Basin_#13),3,second_ <= 1
0 <= secondary_network_error_(Pump_#6,_Basin_#13),2,first_ <= 1
0 <= secondary_network_error_(Pump_#6,_Basin_#13),2,second_ <= 1
0 <= secondary_network_error_(Pump_#6,_Basin_#13),3,first_ <= 1
0 <= secondary_network_error_(Pump_#6,_Basin_#13),3,second_ <= 1
0 <= secondary_network_error_(Outlet_#8,_Basin_#15),2,first_ <= 1
0 <= secondary_network_error_(Outlet_#8,_Basin_#15),2,second_ <= 1
0 <= secondary_network_error_(Outlet_#8,_Basin_#15),3,first_ <= 1
0 <= secondary_network_error_(Outlet_#8,_Basin_#15),3,second_ <= 1
0 <= secondary_network_error_(Pump_#11,_Basin_#15),2,first_ <= 1
0 <= secondary_network_error_(Pump_#11,_Basin_#15),2,second_ <= 1
0 <= secondary_network_error_(Pump_#11,_Basin_#15),3,first_ <= 1
0 <= secondary_network_error_(Pump_#11,_Basin_#15),3,second_ <= 1
secondary_network_relative_error_slack_(Outlet_#3,_Basin_#13),2_ >= 0
secondary_network_relative_error_slack_(Outlet_#3,_Basin_#13),3_ >= 0
secondary_network_relative_error_slack_(Pump_#6,_Basin_#13),2_ >= 0
secondary_network_relative_error_slack_(Pump_#6,_Basin_#13),3_ >= 0
secondary_network_relative_error_slack_(Outlet_#8,_Basin_#15),2_ >= 0
secondary_network_relative_error_slack_(Outlet_#8,_Basin_#15),3_ >= 0
secondary_network_relative_error_slack_(Pump_#11,_Basin_#15),2_ >= 0
secondary_network_relative_error_slack_(Pump_#11,_Basin_#15),3_ >= 0
0 <= average_flow_unit_error_2_ <= 1
0 <= average_flow_unit_error_3_ <= 1
user_demand_fairness_error_slack_UserDemand_#12,3_ >= 0
secondary_network_demand_fairness_error_slack_(Outlet_#3,_Basin_#13),2_ >= 0
secondary_network_demand_fairness_error_slack_(Outlet_#3,_Basin_#13),3_ >= 0
secondary_network_demand_fairness_error_slack_(Pump_#6,_Basin_#13),2_ >= 0
secondary_network_demand_fairness_error_slack_(Pump_#6,_Basin_#13),3_ >= 0
secondary_network_demand_fairness_error_slack_(Outlet_#8,_Basin_#15),2_ >= 0
secondary_network_demand_fairness_error_slack_(Outlet_#8,_Basin_#15),3_ >= 0
secondary_network_demand_fairness_error_slack_(Pump_#11,_Basin_#15),2_ >= 0
secondary_network_demand_fairness_error_slack_(Pump_#11,_Basin_#15),3_ >= 0
average_storage_unit_error_1,lower_ >= 0
average_storage_unit_error_1,upper_ >= 0
level_demand_fairness_error_slack_Basin_#2,1,lower_ >= 0
level_demand_fairness_error_slack_Basin_#2,1,upper_ >= 0
level_demand_fairness_error_slack_Basin_#5,1,lower_ >= 0
level_demand_fairness_error_slack_Basin_#5,1,upper_ >= 0
level_demand_fairness_error_slack_Basin_#7,1,lower_ >= 0
level_demand_fairness_error_slack_Basin_#7,1,upper_ >= 0
level_demand_fairness_error_slack_Basin_#10,1,lower_ >= 0
level_demand_fairness_error_slack_Basin_#10,1,upper_ >= 0
flow_change_Pump_#4_ >= 0
flow_change_Pump_#6_ >= 0
flow_change_Pump_#9_ >= 0
flow_change_Pump_#11_ >= 0
flow_change_Pump_#16_ >= 0
flow_change_Outlet_#3_ >= 0
flow_change_Outlet_#8_ >= 0
flow_change_Outlet_#21_ >= 0
flow_change_slack_Pump_#4,_1_ >= 0
flow_change_slack_Pump_#6,_1_ >= 0
flow_change_slack_Pump_#9,_1_ >= 0
flow_change_slack_Pump_#11,_1_ >= 0
flow_change_slack_Pump_#16,_1_ >= 0
flow_change_slack_Outlet_#3,_1_ >= 0
flow_change_slack_Outlet_#8,_1_ >= 0
flow_change_slack_Outlet_#21,_1_ >= 0
flow_change_slack_Pump_#4,1_ >= 0
flow_change_slack_Pump_#6,1_ >= 0
flow_change_slack_Pump_#9,1_ >= 0
flow_change_slack_Pump_#11,1_ >= 0
flow_change_slack_Pump_#16,1_ >= 0
flow_change_slack_Outlet_#3,1_ >= 0
flow_change_slack_Outlet_#8,1_ >= 0
flow_change_slack_Outlet_#21,1_ >= 0
End
