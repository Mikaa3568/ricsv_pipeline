# ============================================================================
# riscv_nangate45.sdc - Timing Constraints for 45nm Nangate45 CMOS (1.10V, 25C)
# Time unit: 1ns | Capacitive load unit: 1fF
# Target Clock: 4.00 ns (250 MHz)
# ============================================================================

set clk_period 4.00
create_clock -name core_clk -period $clk_period [get_ports clock]

set_clock_uncertainty 0.05 [get_clocks core_clk]
set_clock_transition  0.05 [get_clocks core_clk]

set non_clk_inputs [all_inputs -no_clocks]
set_input_delay  [expr $clk_period * 0.20] -clock core_clk $non_clk_inputs
set_output_delay [expr $clk_period * 0.20] -clock core_clk [all_outputs]

set_driving_cell -lib_cell BUF_X2 -pin Z $non_clk_inputs
set_load 15.0 [all_outputs]

# Asynchronous reset path is false path for synchronous setup check
set_false_path -from [get_ports reset]
