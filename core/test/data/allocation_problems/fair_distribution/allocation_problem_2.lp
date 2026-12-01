minimize
obj: 1 user_demand_error_UserDemand_#2,1,second_ + 1 user_demand_error_UserDemand_#3,1,second_ + 1 user_demand_error_UserDemand_#4,1,second_ + 1 user_demand_error_UserDemand_#5,1,second_ + 1 user_demand_error_UserDemand_#6,1,second_ + 1 user_demand_error_UserDemand_#7,1,second_ + 1 user_demand_error_UserDemand_#8,1,second_ + 1 user_demand_error_UserDemand_#9,1,second_ + 1 user_demand_error_UserDemand_#10,1,second_ + 1 user_demand_error_UserDemand_#11,1,second_ + 1 user_demand_error_UserDemand_#12,1,second_ + 1 user_demand_error_UserDemand_#13,1,second_ + 1 user_demand_error_UserDemand_#14,1,second_ + 1 user_demand_error_UserDemand_#15,1,second_ + 1 user_demand_error_UserDemand_#16,1,second_ + 1 user_demand_error_UserDemand_#17,1,second_ + 1 user_demand_error_UserDemand_#18,1,second_ + 1 user_demand_error_UserDemand_#19,1,second_ + 1 user_demand_error_UserDemand_#20,1,second_ + 1 user_demand_error_UserDemand_#21,1,second_ + 1 user_demand_error_UserDemand_#22,1,second_ + 1 user_demand_error_UserDemand_#23,1,second_ + 1 user_demand_error_UserDemand_#24,1,second_ + 1 user_demand_error_UserDemand_#25,1,second_ + 1 user_demand_error_UserDemand_#26,1,second_
subject to
c1: -1 low_storage_factor_Basin_#1_ <= -1
c2: 0.0030769230769230765 user_demand_error_UserDemand_#2,1,first_ + 0.006153846153846153 user_demand_error_UserDemand_#3,1,first_ + 0.00923076923076923 user_demand_error_UserDemand_#4,1,first_ + 0.012307692307692306 user_demand_error_UserDemand_#5,1,first_ + 0.015384615384615384 user_demand_error_UserDemand_#6,1,first_ + 0.01846153846153846 user_demand_error_UserDemand_#7,1,first_ + 0.021538461538461538 user_demand_error_UserDemand_#8,1,first_ + 0.024615384615384612 user_demand_error_UserDemand_#9,1,first_ + 0.027692307692307686 user_demand_error_UserDemand_#10,1,first_ + 0.030769230769230767 user_demand_error_UserDemand_#11,1,first_ + 0.03384615384615384 user_demand_error_UserDemand_#12,1,first_ + 0.03692307692307692 user_demand_error_UserDemand_#13,1,first_ + 0.04 user_demand_error_UserDemand_#14,1,first_ + 0.043076923076923075 user_demand_error_UserDemand_#15,1,first_ + 0.046153846153846156 user_demand_error_UserDemand_#16,1,first_ + 0.049230769230769224 user_demand_error_UserDemand_#17,1,first_ + 0.052307692307692305 user_demand_error_UserDemand_#18,1,first_ + 0.05538461538461537 user_demand_error_UserDemand_#19,1,first_ + 0.05846153846153846 user_demand_error_UserDemand_#20,1,first_ + 0.061538461538461535 user_demand_error_UserDemand_#21,1,first_ + 0.0646153846153846 user_demand_error_UserDemand_#22,1,first_ + 0.06769230769230768 user_demand_error_UserDemand_#23,1,first_ + 0.07076923076923075 user_demand_error_UserDemand_#24,1,first_ + 0.07384615384615384 user_demand_error_UserDemand_#25,1,first_ + 0.07692307692307691 user_demand_error_UserDemand_#26,1,first_ <= 1
volume_conservation_Basin_#1_: 1 basin_storage_change_Basin_#1_ - 1 flow_(UserDemand_#2,_Basin_#1)_ + 1 flow_(Basin_#1,_UserDemand_#2)_ - 1 flow_(UserDemand_#3,_Basin_#1)_ + 1 flow_(Basin_#1,_UserDemand_#3)_ - 1 flow_(UserDemand_#4,_Basin_#1)_ + 1 flow_(Basin_#1,_UserDemand_#4)_ - 1 flow_(UserDemand_#5,_Basin_#1)_ + 1 flow_(Basin_#1,_UserDemand_#5)_ - 1 flow_(UserDemand_#6,_Basin_#1)_ + 1 flow_(Basin_#1,_UserDemand_#6)_ - 1 flow_(UserDemand_#7,_Basin_#1)_ + 1 flow_(Basin_#1,_UserDemand_#7)_ - 1 flow_(UserDemand_#8,_Basin_#1)_ + 1 flow_(Basin_#1,_UserDemand_#8)_ - 1 flow_(UserDemand_#9,_Basin_#1)_ + 1 flow_(Basin_#1,_UserDemand_#9)_ - 1 flow_(UserDemand_#10,_Basin_#1)_ + 1 flow_(Basin_#1,_UserDemand_#10)_ - 1 flow_(UserDemand_#11,_Basin_#1)_ + 1 flow_(Basin_#1,_UserDemand_#11)_ - 1 flow_(UserDemand_#12,_Basin_#1)_ + 1 flow_(Basin_#1,_UserDemand_#12)_ - 1 flow_(UserDemand_#13,_Basin_#1)_ + 1 flow_(Basin_#1,_UserDemand_#13)_ - 1 flow_(UserDemand_#14,_Basin_#1)_ + 1 flow_(Basin_#1,_UserDemand_#14)_ - 1 flow_(UserDemand_#15,_Basin_#1)_ + 1 flow_(Basin_#1,_UserDemand_#15)_ - 1 flow_(UserDemand_#16,_Basin_#1)_ + 1 flow_(Basin_#1,_UserDemand_#16)_ - 1 flow_(UserDemand_#17,_Basin_#1)_ + 1 flow_(Basin_#1,_UserDemand_#17)_ - 1 flow_(UserDemand_#18,_Basin_#1)_ + 1 flow_(Basin_#1,_UserDemand_#18)_ - 1 flow_(UserDemand_#19,_Basin_#1)_ + 1 flow_(Basin_#1,_UserDemand_#19)_ - 1 flow_(UserDemand_#20,_Basin_#1)_ + 1 flow_(Basin_#1,_UserDemand_#20)_ - 1 flow_(UserDemand_#21,_Basin_#1)_ + 1 flow_(Basin_#1,_UserDemand_#21)_ - 1 flow_(UserDemand_#22,_Basin_#1)_ + 1 flow_(Basin_#1,_UserDemand_#22)_ - 1 flow_(UserDemand_#23,_Basin_#1)_ + 1 flow_(Basin_#1,_UserDemand_#23)_ - 1 flow_(UserDemand_#24,_Basin_#1)_ + 1 flow_(Basin_#1,_UserDemand_#24)_ - 1 flow_(UserDemand_#25,_Basin_#1)_ + 1 flow_(Basin_#1,_UserDemand_#25)_ - 1 flow_(UserDemand_#26,_Basin_#1)_ + 1 flow_(Basin_#1,_UserDemand_#26)_ = 0
user_demand_allocated_sum_constraint_UserDemand_#2_: 1 flow_(Basin_#1,_UserDemand_#2)_ - 1 user_demand_allocated_UserDemand_#2,1_ = 0
user_demand_allocated_sum_constraint_UserDemand_#3_: 1 flow_(Basin_#1,_UserDemand_#3)_ - 1 user_demand_allocated_UserDemand_#3,1_ = 0
user_demand_allocated_sum_constraint_UserDemand_#4_: 1 flow_(Basin_#1,_UserDemand_#4)_ - 1 user_demand_allocated_UserDemand_#4,1_ = 0
user_demand_allocated_sum_constraint_UserDemand_#5_: 1 flow_(Basin_#1,_UserDemand_#5)_ - 1 user_demand_allocated_UserDemand_#5,1_ = 0
user_demand_allocated_sum_constraint_UserDemand_#6_: 1 flow_(Basin_#1,_UserDemand_#6)_ - 1 user_demand_allocated_UserDemand_#6,1_ = 0
user_demand_allocated_sum_constraint_UserDemand_#7_: 1 flow_(Basin_#1,_UserDemand_#7)_ - 1 user_demand_allocated_UserDemand_#7,1_ = 0
user_demand_allocated_sum_constraint_UserDemand_#8_: 1 flow_(Basin_#1,_UserDemand_#8)_ - 1 user_demand_allocated_UserDemand_#8,1_ = 0
user_demand_allocated_sum_constraint_UserDemand_#9_: 1 flow_(Basin_#1,_UserDemand_#9)_ - 1 user_demand_allocated_UserDemand_#9,1_ = 0
user_demand_allocated_sum_constraint_UserDemand_#10_: 1 flow_(Basin_#1,_UserDemand_#10)_ - 1 user_demand_allocated_UserDemand_#10,1_ = 0
user_demand_allocated_sum_constraint_UserDemand_#11_: 1 flow_(Basin_#1,_UserDemand_#11)_ - 1 user_demand_allocated_UserDemand_#11,1_ = 0
user_demand_allocated_sum_constraint_UserDemand_#12_: 1 flow_(Basin_#1,_UserDemand_#12)_ - 1 user_demand_allocated_UserDemand_#12,1_ = 0
user_demand_allocated_sum_constraint_UserDemand_#13_: 1 flow_(Basin_#1,_UserDemand_#13)_ - 1 user_demand_allocated_UserDemand_#13,1_ = 0
user_demand_allocated_sum_constraint_UserDemand_#14_: 1 flow_(Basin_#1,_UserDemand_#14)_ - 1 user_demand_allocated_UserDemand_#14,1_ = 0
user_demand_allocated_sum_constraint_UserDemand_#15_: 1 flow_(Basin_#1,_UserDemand_#15)_ - 1 user_demand_allocated_UserDemand_#15,1_ = 0
user_demand_allocated_sum_constraint_UserDemand_#16_: 1 flow_(Basin_#1,_UserDemand_#16)_ - 1 user_demand_allocated_UserDemand_#16,1_ = 0
user_demand_allocated_sum_constraint_UserDemand_#17_: 1 flow_(Basin_#1,_UserDemand_#17)_ - 1 user_demand_allocated_UserDemand_#17,1_ = 0
user_demand_allocated_sum_constraint_UserDemand_#18_: 1 flow_(Basin_#1,_UserDemand_#18)_ - 1 user_demand_allocated_UserDemand_#18,1_ = 0
user_demand_allocated_sum_constraint_UserDemand_#19_: 1 flow_(Basin_#1,_UserDemand_#19)_ - 1 user_demand_allocated_UserDemand_#19,1_ = 0
user_demand_allocated_sum_constraint_UserDemand_#20_: 1 flow_(Basin_#1,_UserDemand_#20)_ - 1 user_demand_allocated_UserDemand_#20,1_ = 0
user_demand_allocated_sum_constraint_UserDemand_#21_: 1 flow_(Basin_#1,_UserDemand_#21)_ - 1 user_demand_allocated_UserDemand_#21,1_ = 0
user_demand_allocated_sum_constraint_UserDemand_#22_: 1 flow_(Basin_#1,_UserDemand_#22)_ - 1 user_demand_allocated_UserDemand_#22,1_ = 0
user_demand_allocated_sum_constraint_UserDemand_#23_: 1 flow_(Basin_#1,_UserDemand_#23)_ - 1 user_demand_allocated_UserDemand_#23,1_ = 0
user_demand_allocated_sum_constraint_UserDemand_#24_: 1 flow_(Basin_#1,_UserDemand_#24)_ - 1 user_demand_allocated_UserDemand_#24,1_ = 0
user_demand_allocated_sum_constraint_UserDemand_#25_: 1 flow_(Basin_#1,_UserDemand_#25)_ - 1 user_demand_allocated_UserDemand_#25,1_ = 0
user_demand_allocated_sum_constraint_UserDemand_#26_: 1 flow_(Basin_#1,_UserDemand_#26)_ - 1 user_demand_allocated_UserDemand_#26,1_ = 0
user_demand_relative_error_constraint_UserDemand_#2,1_: 1 user_demand_allocated_UserDemand_#2,1_ + 0.0009230769230769231 user_demand_error_UserDemand_#2,1,first_ - 1 user_demand_relative_error_slack_UserDemand_#2,1_ = 0.0009230769230769231
user_demand_relative_error_constraint_UserDemand_#3,1_: 1 user_demand_allocated_UserDemand_#3,1_ + 0.0018461538461538461 user_demand_error_UserDemand_#3,1,first_ - 1 user_demand_relative_error_slack_UserDemand_#3,1_ = 0.0018461538461538461
user_demand_relative_error_constraint_UserDemand_#4,1_: 1 user_demand_allocated_UserDemand_#4,1_ + 0.0027692307692307695 user_demand_error_UserDemand_#4,1,first_ - 1 user_demand_relative_error_slack_UserDemand_#4,1_ = 0.0027692307692307695
user_demand_relative_error_constraint_UserDemand_#5,1_: 1 user_demand_allocated_UserDemand_#5,1_ + 0.0036923076923076922 user_demand_error_UserDemand_#5,1,first_ - 1 user_demand_relative_error_slack_UserDemand_#5,1_ = 0.0036923076923076922
user_demand_relative_error_constraint_UserDemand_#6,1_: 1 user_demand_allocated_UserDemand_#6,1_ + 0.004615384615384616 user_demand_error_UserDemand_#6,1,first_ - 1 user_demand_relative_error_slack_UserDemand_#6,1_ = 0.004615384615384616
user_demand_relative_error_constraint_UserDemand_#7,1_: 1 user_demand_allocated_UserDemand_#7,1_ + 0.005538461538461539 user_demand_error_UserDemand_#7,1,first_ - 1 user_demand_relative_error_slack_UserDemand_#7,1_ = 0.005538461538461539
user_demand_relative_error_constraint_UserDemand_#8,1_: 1 user_demand_allocated_UserDemand_#8,1_ + 0.006461538461538462 user_demand_error_UserDemand_#8,1,first_ - 1 user_demand_relative_error_slack_UserDemand_#8,1_ = 0.006461538461538462
user_demand_relative_error_constraint_UserDemand_#9,1_: 1 user_demand_allocated_UserDemand_#9,1_ + 0.0073846153846153844 user_demand_error_UserDemand_#9,1,first_ - 1 user_demand_relative_error_slack_UserDemand_#9,1_ = 0.0073846153846153844
user_demand_relative_error_constraint_UserDemand_#10,1_: 1 user_demand_allocated_UserDemand_#10,1_ + 0.008307692307692308 user_demand_error_UserDemand_#10,1,first_ - 1 user_demand_relative_error_slack_UserDemand_#10,1_ = 0.008307692307692308
user_demand_relative_error_constraint_UserDemand_#11,1_: 1 user_demand_allocated_UserDemand_#11,1_ + 0.009230769230769232 user_demand_error_UserDemand_#11,1,first_ - 1 user_demand_relative_error_slack_UserDemand_#11,1_ = 0.009230769230769232
user_demand_relative_error_constraint_UserDemand_#12,1_: 1 user_demand_allocated_UserDemand_#12,1_ + 0.010153846153846154 user_demand_error_UserDemand_#12,1,first_ - 1 user_demand_relative_error_slack_UserDemand_#12,1_ = 0.010153846153846154
user_demand_relative_error_constraint_UserDemand_#13,1_: 1 user_demand_allocated_UserDemand_#13,1_ + 0.011076923076923078 user_demand_error_UserDemand_#13,1,first_ - 1 user_demand_relative_error_slack_UserDemand_#13,1_ = 0.011076923076923078
user_demand_relative_error_constraint_UserDemand_#14,1_: 1 user_demand_allocated_UserDemand_#14,1_ + 0.012000000000000002 user_demand_error_UserDemand_#14,1,first_ - 1 user_demand_relative_error_slack_UserDemand_#14,1_ = 0.012000000000000002
user_demand_relative_error_constraint_UserDemand_#15,1_: 1 user_demand_allocated_UserDemand_#15,1_ + 0.012923076923076924 user_demand_error_UserDemand_#15,1,first_ - 1 user_demand_relative_error_slack_UserDemand_#15,1_ = 0.012923076923076924
user_demand_relative_error_constraint_UserDemand_#16,1_: 1 user_demand_allocated_UserDemand_#16,1_ + 0.013846153846153848 user_demand_error_UserDemand_#16,1,first_ - 1 user_demand_relative_error_slack_UserDemand_#16,1_ = 0.013846153846153848
user_demand_relative_error_constraint_UserDemand_#17,1_: 1 user_demand_allocated_UserDemand_#17,1_ + 0.014769230769230769 user_demand_error_UserDemand_#17,1,first_ - 1 user_demand_relative_error_slack_UserDemand_#17,1_ = 0.014769230769230769
user_demand_relative_error_constraint_UserDemand_#18,1_: 1 user_demand_allocated_UserDemand_#18,1_ + 0.015692307692307693 user_demand_error_UserDemand_#18,1,first_ - 1 user_demand_relative_error_slack_UserDemand_#18,1_ = 0.015692307692307693
user_demand_relative_error_constraint_UserDemand_#19,1_: 1 user_demand_allocated_UserDemand_#19,1_ + 0.016615384615384615 user_demand_error_UserDemand_#19,1,first_ - 1 user_demand_relative_error_slack_UserDemand_#19,1_ = 0.016615384615384615
user_demand_relative_error_constraint_UserDemand_#20,1_: 1 user_demand_allocated_UserDemand_#20,1_ + 0.01753846153846154 user_demand_error_UserDemand_#20,1,first_ - 1 user_demand_relative_error_slack_UserDemand_#20,1_ = 0.01753846153846154
user_demand_relative_error_constraint_UserDemand_#21,1_: 1 user_demand_allocated_UserDemand_#21,1_ + 0.018461538461538463 user_demand_error_UserDemand_#21,1,first_ - 1 user_demand_relative_error_slack_UserDemand_#21,1_ = 0.018461538461538463
user_demand_relative_error_constraint_UserDemand_#22,1_: 1 user_demand_allocated_UserDemand_#22,1_ + 0.019384615384615386 user_demand_error_UserDemand_#22,1,first_ - 1 user_demand_relative_error_slack_UserDemand_#22,1_ = 0.019384615384615386
user_demand_relative_error_constraint_UserDemand_#23,1_: 1 user_demand_allocated_UserDemand_#23,1_ + 0.020307692307692308 user_demand_error_UserDemand_#23,1,first_ - 1 user_demand_relative_error_slack_UserDemand_#23,1_ = 0.020307692307692308
user_demand_relative_error_constraint_UserDemand_#24,1_: 1 user_demand_allocated_UserDemand_#24,1_ + 0.02123076923076923 user_demand_error_UserDemand_#24,1,first_ - 1 user_demand_relative_error_slack_UserDemand_#24,1_ = 0.02123076923076923
user_demand_relative_error_constraint_UserDemand_#25,1_: 1 user_demand_allocated_UserDemand_#25,1_ + 0.022153846153846156 user_demand_error_UserDemand_#25,1,first_ - 1 user_demand_relative_error_slack_UserDemand_#25,1_ = 0.022153846153846156
user_demand_relative_error_constraint_UserDemand_#26,1_: 1 user_demand_allocated_UserDemand_#26,1_ + 0.023076923076923078 user_demand_error_UserDemand_#26,1,first_ - 1 user_demand_relative_error_slack_UserDemand_#26,1_ = 0.023076923076923078
user_demand_return_flow_UserDemand_#2_: 1 flow_(UserDemand_#2,_Basin_#1)_ = 0
user_demand_return_flow_UserDemand_#3_: 1 flow_(UserDemand_#3,_Basin_#1)_ = 0
user_demand_return_flow_UserDemand_#4_: 1 flow_(UserDemand_#4,_Basin_#1)_ = 0
user_demand_return_flow_UserDemand_#5_: 1 flow_(UserDemand_#5,_Basin_#1)_ = 0
user_demand_return_flow_UserDemand_#6_: 1 flow_(UserDemand_#6,_Basin_#1)_ = 0
user_demand_return_flow_UserDemand_#7_: 1 flow_(UserDemand_#7,_Basin_#1)_ = 0
user_demand_return_flow_UserDemand_#8_: 1 flow_(UserDemand_#8,_Basin_#1)_ = 0
user_demand_return_flow_UserDemand_#9_: 1 flow_(UserDemand_#9,_Basin_#1)_ = 0
user_demand_return_flow_UserDemand_#10_: 1 flow_(UserDemand_#10,_Basin_#1)_ = 0
user_demand_return_flow_UserDemand_#11_: 1 flow_(UserDemand_#11,_Basin_#1)_ = 0
user_demand_return_flow_UserDemand_#12_: 1 flow_(UserDemand_#12,_Basin_#1)_ = 0
user_demand_return_flow_UserDemand_#13_: 1 flow_(UserDemand_#13,_Basin_#1)_ = 0
user_demand_return_flow_UserDemand_#14_: 1 flow_(UserDemand_#14,_Basin_#1)_ = 0
user_demand_return_flow_UserDemand_#15_: 1 flow_(UserDemand_#15,_Basin_#1)_ = 0
user_demand_return_flow_UserDemand_#16_: 1 flow_(UserDemand_#16,_Basin_#1)_ = 0
user_demand_return_flow_UserDemand_#17_: 1 flow_(UserDemand_#17,_Basin_#1)_ = 0
user_demand_return_flow_UserDemand_#18_: 1 flow_(UserDemand_#18,_Basin_#1)_ = 0
user_demand_return_flow_UserDemand_#19_: 1 flow_(UserDemand_#19,_Basin_#1)_ = 0
user_demand_return_flow_UserDemand_#20_: 1 flow_(UserDemand_#20,_Basin_#1)_ = 0
user_demand_return_flow_UserDemand_#21_: 1 flow_(UserDemand_#21,_Basin_#1)_ = 0
user_demand_return_flow_UserDemand_#22_: 1 flow_(UserDemand_#22,_Basin_#1)_ = 0
user_demand_return_flow_UserDemand_#23_: 1 flow_(UserDemand_#23,_Basin_#1)_ = 0
user_demand_return_flow_UserDemand_#24_: 1 flow_(UserDemand_#24,_Basin_#1)_ = 0
user_demand_return_flow_UserDemand_#25_: 1 flow_(UserDemand_#25,_Basin_#1)_ = 0
user_demand_return_flow_UserDemand_#26_: 1 flow_(UserDemand_#26,_Basin_#1)_ = 0
average_flow_unit_error_constraint_1_: -0.0030769230769230765 user_demand_error_UserDemand_#2,1,first_ - 0.006153846153846153 user_demand_error_UserDemand_#3,1,first_ - 0.00923076923076923 user_demand_error_UserDemand_#4,1,first_ - 0.012307692307692306 user_demand_error_UserDemand_#5,1,first_ - 0.015384615384615384 user_demand_error_UserDemand_#6,1,first_ - 0.01846153846153846 user_demand_error_UserDemand_#7,1,first_ - 0.021538461538461538 user_demand_error_UserDemand_#8,1,first_ - 0.024615384615384612 user_demand_error_UserDemand_#9,1,first_ - 0.027692307692307686 user_demand_error_UserDemand_#10,1,first_ - 0.030769230769230767 user_demand_error_UserDemand_#11,1,first_ - 0.03384615384615384 user_demand_error_UserDemand_#12,1,first_ - 0.03692307692307692 user_demand_error_UserDemand_#13,1,first_ - 0.04 user_demand_error_UserDemand_#14,1,first_ - 0.043076923076923075 user_demand_error_UserDemand_#15,1,first_ - 0.046153846153846156 user_demand_error_UserDemand_#16,1,first_ - 0.049230769230769224 user_demand_error_UserDemand_#17,1,first_ - 0.052307692307692305 user_demand_error_UserDemand_#18,1,first_ - 0.05538461538461537 user_demand_error_UserDemand_#19,1,first_ - 0.05846153846153846 user_demand_error_UserDemand_#20,1,first_ - 0.061538461538461535 user_demand_error_UserDemand_#21,1,first_ - 0.0646153846153846 user_demand_error_UserDemand_#22,1,first_ - 0.06769230769230768 user_demand_error_UserDemand_#23,1,first_ - 0.07076923076923075 user_demand_error_UserDemand_#24,1,first_ - 0.07384615384615384 user_demand_error_UserDemand_#25,1,first_ - 0.07692307692307691 user_demand_error_UserDemand_#26,1,first_ + 1 average_flow_unit_error_1_ = 0
user_demand_fairness_error_constraint_UserDemand_#2,1_: -1 user_demand_error_UserDemand_#2,1,first_ + 1 user_demand_error_UserDemand_#2,1,second_ + 1 average_flow_unit_error_1_ - 1 user_demand_fairness_error_slack_UserDemand_#2,1_ = 0
user_demand_fairness_error_constraint_UserDemand_#3,1_: -1 user_demand_error_UserDemand_#3,1,first_ + 1 user_demand_error_UserDemand_#3,1,second_ + 1 average_flow_unit_error_1_ - 1 user_demand_fairness_error_slack_UserDemand_#3,1_ = 0
user_demand_fairness_error_constraint_UserDemand_#4,1_: -1 user_demand_error_UserDemand_#4,1,first_ + 1 user_demand_error_UserDemand_#4,1,second_ + 1 average_flow_unit_error_1_ - 1 user_demand_fairness_error_slack_UserDemand_#4,1_ = 0
user_demand_fairness_error_constraint_UserDemand_#5,1_: -1 user_demand_error_UserDemand_#5,1,first_ + 1 user_demand_error_UserDemand_#5,1,second_ + 1 average_flow_unit_error_1_ - 1 user_demand_fairness_error_slack_UserDemand_#5,1_ = 0
user_demand_fairness_error_constraint_UserDemand_#6,1_: -1 user_demand_error_UserDemand_#6,1,first_ + 1 user_demand_error_UserDemand_#6,1,second_ + 1 average_flow_unit_error_1_ - 1 user_demand_fairness_error_slack_UserDemand_#6,1_ = 0
user_demand_fairness_error_constraint_UserDemand_#7,1_: -1 user_demand_error_UserDemand_#7,1,first_ + 1 user_demand_error_UserDemand_#7,1,second_ + 1 average_flow_unit_error_1_ - 1 user_demand_fairness_error_slack_UserDemand_#7,1_ = 0
user_demand_fairness_error_constraint_UserDemand_#8,1_: -1 user_demand_error_UserDemand_#8,1,first_ + 1 user_demand_error_UserDemand_#8,1,second_ + 1 average_flow_unit_error_1_ - 1 user_demand_fairness_error_slack_UserDemand_#8,1_ = 0
user_demand_fairness_error_constraint_UserDemand_#9,1_: -1 user_demand_error_UserDemand_#9,1,first_ + 1 user_demand_error_UserDemand_#9,1,second_ + 1 average_flow_unit_error_1_ - 1 user_demand_fairness_error_slack_UserDemand_#9,1_ = 0
user_demand_fairness_error_constraint_UserDemand_#10,1_: -1 user_demand_error_UserDemand_#10,1,first_ + 1 user_demand_error_UserDemand_#10,1,second_ + 1 average_flow_unit_error_1_ - 1 user_demand_fairness_error_slack_UserDemand_#10,1_ = 0
user_demand_fairness_error_constraint_UserDemand_#11,1_: -1 user_demand_error_UserDemand_#11,1,first_ + 1 user_demand_error_UserDemand_#11,1,second_ + 1 average_flow_unit_error_1_ - 1 user_demand_fairness_error_slack_UserDemand_#11,1_ = 0
user_demand_fairness_error_constraint_UserDemand_#12,1_: -1 user_demand_error_UserDemand_#12,1,first_ + 1 user_demand_error_UserDemand_#12,1,second_ + 1 average_flow_unit_error_1_ - 1 user_demand_fairness_error_slack_UserDemand_#12,1_ = 0
user_demand_fairness_error_constraint_UserDemand_#13,1_: -1 user_demand_error_UserDemand_#13,1,first_ + 1 user_demand_error_UserDemand_#13,1,second_ + 1 average_flow_unit_error_1_ - 1 user_demand_fairness_error_slack_UserDemand_#13,1_ = 0
user_demand_fairness_error_constraint_UserDemand_#14,1_: -1 user_demand_error_UserDemand_#14,1,first_ + 1 user_demand_error_UserDemand_#14,1,second_ + 1 average_flow_unit_error_1_ - 1 user_demand_fairness_error_slack_UserDemand_#14,1_ = 0
user_demand_fairness_error_constraint_UserDemand_#15,1_: -1 user_demand_error_UserDemand_#15,1,first_ + 1 user_demand_error_UserDemand_#15,1,second_ + 1 average_flow_unit_error_1_ - 1 user_demand_fairness_error_slack_UserDemand_#15,1_ = 0
user_demand_fairness_error_constraint_UserDemand_#16,1_: -1 user_demand_error_UserDemand_#16,1,first_ + 1 user_demand_error_UserDemand_#16,1,second_ + 1 average_flow_unit_error_1_ - 1 user_demand_fairness_error_slack_UserDemand_#16,1_ = 0
user_demand_fairness_error_constraint_UserDemand_#17,1_: -1 user_demand_error_UserDemand_#17,1,first_ + 1 user_demand_error_UserDemand_#17,1,second_ + 1 average_flow_unit_error_1_ - 1 user_demand_fairness_error_slack_UserDemand_#17,1_ = 0
user_demand_fairness_error_constraint_UserDemand_#18,1_: -1 user_demand_error_UserDemand_#18,1,first_ + 1 user_demand_error_UserDemand_#18,1,second_ + 1 average_flow_unit_error_1_ - 1 user_demand_fairness_error_slack_UserDemand_#18,1_ = 0
user_demand_fairness_error_constraint_UserDemand_#19,1_: -1 user_demand_error_UserDemand_#19,1,first_ + 1 user_demand_error_UserDemand_#19,1,second_ + 1 average_flow_unit_error_1_ - 1 user_demand_fairness_error_slack_UserDemand_#19,1_ = 0
user_demand_fairness_error_constraint_UserDemand_#20,1_: -1 user_demand_error_UserDemand_#20,1,first_ + 1 user_demand_error_UserDemand_#20,1,second_ + 1 average_flow_unit_error_1_ - 1 user_demand_fairness_error_slack_UserDemand_#20,1_ = 0
user_demand_fairness_error_constraint_UserDemand_#21,1_: -1 user_demand_error_UserDemand_#21,1,first_ + 1 user_demand_error_UserDemand_#21,1,second_ + 1 average_flow_unit_error_1_ - 1 user_demand_fairness_error_slack_UserDemand_#21,1_ = 0
user_demand_fairness_error_constraint_UserDemand_#22,1_: -1 user_demand_error_UserDemand_#22,1,first_ + 1 user_demand_error_UserDemand_#22,1,second_ + 1 average_flow_unit_error_1_ - 1 user_demand_fairness_error_slack_UserDemand_#22,1_ = 0
user_demand_fairness_error_constraint_UserDemand_#23,1_: -1 user_demand_error_UserDemand_#23,1,first_ + 1 user_demand_error_UserDemand_#23,1,second_ + 1 average_flow_unit_error_1_ - 1 user_demand_fairness_error_slack_UserDemand_#23,1_ = 0
user_demand_fairness_error_constraint_UserDemand_#24,1_: -1 user_demand_error_UserDemand_#24,1,first_ + 1 user_demand_error_UserDemand_#24,1,second_ + 1 average_flow_unit_error_1_ - 1 user_demand_fairness_error_slack_UserDemand_#24,1_ = 0
user_demand_fairness_error_constraint_UserDemand_#25,1_: -1 user_demand_error_UserDemand_#25,1,first_ + 1 user_demand_error_UserDemand_#25,1,second_ + 1 average_flow_unit_error_1_ - 1 user_demand_fairness_error_slack_UserDemand_#25,1_ = 0
user_demand_fairness_error_constraint_UserDemand_#26,1_: -1 user_demand_error_UserDemand_#26,1,first_ + 1 user_demand_error_UserDemand_#26,1,second_ + 1 average_flow_unit_error_1_ - 1 user_demand_fairness_error_slack_UserDemand_#26,1_ = 0
Bounds
basin_storage_change_Basin_#1_ >= 0
0 <= low_storage_factor_Basin_#1_ <= 1
0 <= flow_(UserDemand_#2,_Basin_#1)_ <= 0.0009230769230769231
flow_(Basin_#1,_UserDemand_#2)_ = 0
0 <= flow_(UserDemand_#3,_Basin_#1)_ <= 0.0018461538461538461
flow_(Basin_#1,_UserDemand_#3)_ = 0
0 <= flow_(UserDemand_#4,_Basin_#1)_ <= 0.0027692307692307695
flow_(Basin_#1,_UserDemand_#4)_ = 0
0 <= flow_(UserDemand_#5,_Basin_#1)_ <= 0.0036923076923076922
flow_(Basin_#1,_UserDemand_#5)_ = 0
0 <= flow_(UserDemand_#6,_Basin_#1)_ <= 0.004615384615384616
flow_(Basin_#1,_UserDemand_#6)_ = 0
0 <= flow_(UserDemand_#7,_Basin_#1)_ <= 0.005538461538461539
flow_(Basin_#1,_UserDemand_#7)_ = 0
0 <= flow_(UserDemand_#8,_Basin_#1)_ <= 0.006461538461538462
flow_(Basin_#1,_UserDemand_#8)_ = 0
0 <= flow_(UserDemand_#9,_Basin_#1)_ <= 0.0073846153846153844
flow_(Basin_#1,_UserDemand_#9)_ = 0
0 <= flow_(UserDemand_#10,_Basin_#1)_ <= 0.008307692307692308
flow_(Basin_#1,_UserDemand_#10)_ = 0
0 <= flow_(UserDemand_#11,_Basin_#1)_ <= 0.009230769230769232
flow_(Basin_#1,_UserDemand_#11)_ = 0
0 <= flow_(UserDemand_#12,_Basin_#1)_ <= 0.010153846153846154
flow_(Basin_#1,_UserDemand_#12)_ = 0
0 <= flow_(UserDemand_#13,_Basin_#1)_ <= 0.011076923076923078
flow_(Basin_#1,_UserDemand_#13)_ = 0
0 <= flow_(UserDemand_#14,_Basin_#1)_ <= 0.012000000000000002
flow_(Basin_#1,_UserDemand_#14)_ = 0
0 <= flow_(UserDemand_#15,_Basin_#1)_ <= 0.012923076923076924
flow_(Basin_#1,_UserDemand_#15)_ = 0
0 <= flow_(UserDemand_#16,_Basin_#1)_ <= 0.013846153846153848
flow_(Basin_#1,_UserDemand_#16)_ = 0
0 <= flow_(UserDemand_#17,_Basin_#1)_ <= 0.014769230769230769
flow_(Basin_#1,_UserDemand_#17)_ = 0
0 <= flow_(UserDemand_#18,_Basin_#1)_ <= 0.015692307692307693
flow_(Basin_#1,_UserDemand_#18)_ = 0
0 <= flow_(UserDemand_#19,_Basin_#1)_ <= 0.016615384615384615
flow_(Basin_#1,_UserDemand_#19)_ = 0
0 <= flow_(UserDemand_#20,_Basin_#1)_ <= 0.01753846153846154
flow_(Basin_#1,_UserDemand_#20)_ = 0
0 <= flow_(UserDemand_#21,_Basin_#1)_ <= 0.018461538461538463
flow_(Basin_#1,_UserDemand_#21)_ = 0
0 <= flow_(UserDemand_#22,_Basin_#1)_ <= 0.019384615384615386
flow_(Basin_#1,_UserDemand_#22)_ = 0
0 <= flow_(UserDemand_#23,_Basin_#1)_ <= 0.020307692307692308
flow_(Basin_#1,_UserDemand_#23)_ = 0
0 <= flow_(UserDemand_#24,_Basin_#1)_ <= 0.02123076923076923
flow_(Basin_#1,_UserDemand_#24)_ = 0
0 <= flow_(UserDemand_#25,_Basin_#1)_ <= 0.022153846153846156
flow_(Basin_#1,_UserDemand_#25)_ = 0
0 <= flow_(UserDemand_#26,_Basin_#1)_ <= 0.023076923076923078
flow_(Basin_#1,_UserDemand_#26)_ = 0
0 <= user_demand_allocated_UserDemand_#2,1_ <= 0.0009230769230769231
0 <= user_demand_allocated_UserDemand_#3,1_ <= 0.0018461538461538461
0 <= user_demand_allocated_UserDemand_#4,1_ <= 0.0027692307692307695
0 <= user_demand_allocated_UserDemand_#5,1_ <= 0.0036923076923076922
0 <= user_demand_allocated_UserDemand_#6,1_ <= 0.004615384615384616
0 <= user_demand_allocated_UserDemand_#7,1_ <= 0.005538461538461539
0 <= user_demand_allocated_UserDemand_#8,1_ <= 0.006461538461538462
0 <= user_demand_allocated_UserDemand_#9,1_ <= 0.0073846153846153844
0 <= user_demand_allocated_UserDemand_#10,1_ <= 0.008307692307692308
0 <= user_demand_allocated_UserDemand_#11,1_ <= 0.009230769230769232
0 <= user_demand_allocated_UserDemand_#12,1_ <= 0.010153846153846154
0 <= user_demand_allocated_UserDemand_#13,1_ <= 0.011076923076923078
0 <= user_demand_allocated_UserDemand_#14,1_ <= 0.012000000000000002
0 <= user_demand_allocated_UserDemand_#15,1_ <= 0.012923076923076924
0 <= user_demand_allocated_UserDemand_#16,1_ <= 0.013846153846153848
0 <= user_demand_allocated_UserDemand_#17,1_ <= 0.014769230769230769
0 <= user_demand_allocated_UserDemand_#18,1_ <= 0.015692307692307693
0 <= user_demand_allocated_UserDemand_#19,1_ <= 0.016615384615384615
0 <= user_demand_allocated_UserDemand_#20,1_ <= 0.01753846153846154
0 <= user_demand_allocated_UserDemand_#21,1_ <= 0.018461538461538463
0 <= user_demand_allocated_UserDemand_#22,1_ <= 0.019384615384615386
0 <= user_demand_allocated_UserDemand_#23,1_ <= 0.020307692307692308
0 <= user_demand_allocated_UserDemand_#24,1_ <= 0.02123076923076923
0 <= user_demand_allocated_UserDemand_#25,1_ <= 0.022153846153846156
0 <= user_demand_allocated_UserDemand_#26,1_ <= 0.023076923076923078
0 <= user_demand_error_UserDemand_#2,1,first_ <= 1
0 <= user_demand_error_UserDemand_#2,1,second_ <= 1
0 <= user_demand_error_UserDemand_#3,1,first_ <= 1
0 <= user_demand_error_UserDemand_#3,1,second_ <= 1
0 <= user_demand_error_UserDemand_#4,1,first_ <= 1
0 <= user_demand_error_UserDemand_#4,1,second_ <= 1
0 <= user_demand_error_UserDemand_#5,1,first_ <= 1
0 <= user_demand_error_UserDemand_#5,1,second_ <= 1
0 <= user_demand_error_UserDemand_#6,1,first_ <= 1
0 <= user_demand_error_UserDemand_#6,1,second_ <= 1
0 <= user_demand_error_UserDemand_#7,1,first_ <= 1
0 <= user_demand_error_UserDemand_#7,1,second_ <= 1
0 <= user_demand_error_UserDemand_#8,1,first_ <= 1
0 <= user_demand_error_UserDemand_#8,1,second_ <= 1
0 <= user_demand_error_UserDemand_#9,1,first_ <= 1
0 <= user_demand_error_UserDemand_#9,1,second_ <= 1
0 <= user_demand_error_UserDemand_#10,1,first_ <= 1
0 <= user_demand_error_UserDemand_#10,1,second_ <= 1
0 <= user_demand_error_UserDemand_#11,1,first_ <= 1
0 <= user_demand_error_UserDemand_#11,1,second_ <= 1
0 <= user_demand_error_UserDemand_#12,1,first_ <= 1
0 <= user_demand_error_UserDemand_#12,1,second_ <= 1
0 <= user_demand_error_UserDemand_#13,1,first_ <= 1
0 <= user_demand_error_UserDemand_#13,1,second_ <= 1
0 <= user_demand_error_UserDemand_#14,1,first_ <= 1
0 <= user_demand_error_UserDemand_#14,1,second_ <= 1
0 <= user_demand_error_UserDemand_#15,1,first_ <= 1
0 <= user_demand_error_UserDemand_#15,1,second_ <= 1
0 <= user_demand_error_UserDemand_#16,1,first_ <= 1
0 <= user_demand_error_UserDemand_#16,1,second_ <= 1
0 <= user_demand_error_UserDemand_#17,1,first_ <= 1
0 <= user_demand_error_UserDemand_#17,1,second_ <= 1
0 <= user_demand_error_UserDemand_#18,1,first_ <= 1
0 <= user_demand_error_UserDemand_#18,1,second_ <= 1
0 <= user_demand_error_UserDemand_#19,1,first_ <= 1
0 <= user_demand_error_UserDemand_#19,1,second_ <= 1
0 <= user_demand_error_UserDemand_#20,1,first_ <= 1
0 <= user_demand_error_UserDemand_#20,1,second_ <= 1
0 <= user_demand_error_UserDemand_#21,1,first_ <= 1
0 <= user_demand_error_UserDemand_#21,1,second_ <= 1
0 <= user_demand_error_UserDemand_#22,1,first_ <= 1
0 <= user_demand_error_UserDemand_#22,1,second_ <= 1
0 <= user_demand_error_UserDemand_#23,1,first_ <= 1
0 <= user_demand_error_UserDemand_#23,1,second_ <= 1
0 <= user_demand_error_UserDemand_#24,1,first_ <= 1
0 <= user_demand_error_UserDemand_#24,1,second_ <= 1
0 <= user_demand_error_UserDemand_#25,1,first_ <= 1
0 <= user_demand_error_UserDemand_#25,1,second_ <= 1
0 <= user_demand_error_UserDemand_#26,1,first_ <= 1
0 <= user_demand_error_UserDemand_#26,1,second_ <= 1
user_demand_relative_error_slack_UserDemand_#2,1_ >= 0
user_demand_relative_error_slack_UserDemand_#3,1_ >= 0
user_demand_relative_error_slack_UserDemand_#4,1_ >= 0
user_demand_relative_error_slack_UserDemand_#5,1_ >= 0
user_demand_relative_error_slack_UserDemand_#6,1_ >= 0
user_demand_relative_error_slack_UserDemand_#7,1_ >= 0
user_demand_relative_error_slack_UserDemand_#8,1_ >= 0
user_demand_relative_error_slack_UserDemand_#9,1_ >= 0
user_demand_relative_error_slack_UserDemand_#10,1_ >= 0
user_demand_relative_error_slack_UserDemand_#11,1_ >= 0
user_demand_relative_error_slack_UserDemand_#12,1_ >= 0
user_demand_relative_error_slack_UserDemand_#13,1_ >= 0
user_demand_relative_error_slack_UserDemand_#14,1_ >= 0
user_demand_relative_error_slack_UserDemand_#15,1_ >= 0
user_demand_relative_error_slack_UserDemand_#16,1_ >= 0
user_demand_relative_error_slack_UserDemand_#17,1_ >= 0
user_demand_relative_error_slack_UserDemand_#18,1_ >= 0
user_demand_relative_error_slack_UserDemand_#19,1_ >= 0
user_demand_relative_error_slack_UserDemand_#20,1_ >= 0
user_demand_relative_error_slack_UserDemand_#21,1_ >= 0
user_demand_relative_error_slack_UserDemand_#22,1_ >= 0
user_demand_relative_error_slack_UserDemand_#23,1_ >= 0
user_demand_relative_error_slack_UserDemand_#24,1_ >= 0
user_demand_relative_error_slack_UserDemand_#25,1_ >= 0
user_demand_relative_error_slack_UserDemand_#26,1_ >= 0
0 <= average_flow_unit_error_1_ <= 1
user_demand_fairness_error_slack_UserDemand_#2,1_ >= 0
user_demand_fairness_error_slack_UserDemand_#3,1_ >= 0
user_demand_fairness_error_slack_UserDemand_#4,1_ >= 0
user_demand_fairness_error_slack_UserDemand_#5,1_ >= 0
user_demand_fairness_error_slack_UserDemand_#6,1_ >= 0
user_demand_fairness_error_slack_UserDemand_#7,1_ >= 0
user_demand_fairness_error_slack_UserDemand_#8,1_ >= 0
user_demand_fairness_error_slack_UserDemand_#9,1_ >= 0
user_demand_fairness_error_slack_UserDemand_#10,1_ >= 0
user_demand_fairness_error_slack_UserDemand_#11,1_ >= 0
user_demand_fairness_error_slack_UserDemand_#12,1_ >= 0
user_demand_fairness_error_slack_UserDemand_#13,1_ >= 0
user_demand_fairness_error_slack_UserDemand_#14,1_ >= 0
user_demand_fairness_error_slack_UserDemand_#15,1_ >= 0
user_demand_fairness_error_slack_UserDemand_#16,1_ >= 0
user_demand_fairness_error_slack_UserDemand_#17,1_ >= 0
user_demand_fairness_error_slack_UserDemand_#18,1_ >= 0
user_demand_fairness_error_slack_UserDemand_#19,1_ >= 0
user_demand_fairness_error_slack_UserDemand_#20,1_ >= 0
user_demand_fairness_error_slack_UserDemand_#21,1_ >= 0
user_demand_fairness_error_slack_UserDemand_#22,1_ >= 0
user_demand_fairness_error_slack_UserDemand_#23,1_ >= 0
user_demand_fairness_error_slack_UserDemand_#24,1_ >= 0
user_demand_fairness_error_slack_UserDemand_#25,1_ >= 0
user_demand_fairness_error_slack_UserDemand_#26,1_ >= 0
End
