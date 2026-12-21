# ============================================================================
# 02_openroad_pnr.tcl - Full RTL-to-DEF Place & Route on Nangate45 (45nm CMOS)
# ============================================================================
set pdk_dir "/pdk"
set tech_lef "${pdk_dir}/lef/NangateOpenCellLibrary.tech.lef"
set sc_lef   "${pdk_dir}/lef/NangateOpenCellLibrary.macro.mod.lef"
set lib_typ  "${pdk_dir}/lib/NangateOpenCellLibrary_typical.lib"

set_thread_count 4

puts "=================================================================="
puts " --- STAGE 1: Reading Nangate45 LEF/LIB & Synthesized Netlist ---"
puts "=================================================================="
read_liberty $lib_typ
read_lef $tech_lef
read_lef $sc_lef

read_verilog out/PROCESSOR_PIPELINE_synth.v
link_design PROCESSOR_PIPELINE
read_sdc constraints/riscv_nangate45.sdc

# Dont-use congestion/filler cells during optimization
set_dont_use {TAPCELL_X1 FILLCELL_* AOI211_X1 OAI211_X1}

# Set official Nangate45 layer RC & wire RC
source "${pdk_dir}/setRC.tcl"

puts "=================================================================="
puts " --- STAGE 2: Floorplan, Tracks, Tapcells, IO Pins & M1-M4-M7 PDN ---"
puts "=================================================================="
initialize_floorplan \
    -utilization 34 \
    -aspect_ratio 1.0 \
    -core_space 22.0 \
    -site FreePDK45_38x28_10R_NP_162NW_34O

source "${pdk_dir}/make_tracks.tcl"

# Insert Endcap & Welltap cells (TAPCELL_X1)
tapcell \
    -distance 120 \
    -tapcell_master TAPCELL_X1 \
    -endcap_master TAPCELL_X1

# Spread all 138 I/O pins symmetrically around all 4 sides of the die perimeter
place_pins -hor_layers metal5 -ver_layers metal6 -min_distance 6.0

# Global power/ground connections, Dual M8/M9 Core Power Ring & Orthogonal Mesh
source "${pdk_dir}/global_connect.tcl"
set_voltage_domain -name {CORE} -power {VDD} -ground {VSS}
define_pdn_grid -name {grid} -voltage_domains {CORE} -pins {metal8 metal9}

add_pdn_ring \
    -grid {grid} \
    -layers {metal8 metal9} \
    -widths {4.0 4.0} \
    -spacings {2.0 2.0} \
    -core_offsets {4.0 4.0} \
    -add_connect

add_pdn_stripe -grid {grid} -layer {metal1} -width {0.17} -pitch {2.4}  -offset {0} -followpins
add_pdn_stripe -grid {grid} -layer {metal4} -width {0.48} -pitch {56.0} -offset {2}
add_pdn_stripe -grid {grid} -layer {metal7} -width {1.40} -pitch {30.0} -offset {2} -extend_to_core_ring
add_pdn_stripe -grid {grid} -layer {metal8} -width {1.40} -pitch {30.0} -offset {2} -extend_to_core_ring

add_pdn_connect -grid {grid} -layers {metal1 metal4}
add_pdn_connect -grid {grid} -layers {metal4 metal7}
add_pdn_connect -grid {grid} -layers {metal7 metal8}
pdngen

write_db save/01_floorplan_pdn.odb

puts "=================================================================="
puts " --- STAGE 3: Global & Detailed Placement ---"
puts "=================================================================="
set_placement_padding -global -left 2 -right 2

global_placement -density 0.42 -timing_driven
estimate_parasitics -placement
repair_design
repair_tie_fanout -separation 20 LOGIC1_X1/Z
repair_tie_fanout -separation 20 LOGIC0_X1/Z

detailed_placement
check_placement -verbose

report_worst_slack -max >  reports/02_placement_sta.rpt
report_tns              >> reports/02_placement_sta.rpt
write_db save/02_placed.odb

puts "=================================================================="
puts " --- STAGE 4: Clock Tree Synthesis (CTS) & Post-CTS Repair ---"
puts "=================================================================="
clock_tree_synthesis \
    -root_buf CLKBUF_X3 \
    -buf_list {CLKBUF_X1 CLKBUF_X2 CLKBUF_X3} \
    -sink_clustering_enable \
    -sink_clustering_size 20 \
    -sink_clustering_max_diameter 50

set_propagated_clock [all_clocks]
estimate_parasitics -placement
repair_clock_nets
detailed_placement

estimate_parasitics -placement
repair_timing -setup -hold -hold_margin 0.01 -max_buffer_percent 40
detailed_placement
check_placement -verbose

report_cts -out_file reports/03_cts.rpt
write_db save/03_cts.odb

puts "=================================================================="
puts " --- STAGE 5: Global & Detailed Routing (TritonRoute M2-M10) ---"
puts "=================================================================="
set_global_routing_layer_adjustment metal2-metal3 0.5
set_global_routing_layer_adjustment metal4-metal7 0.25
set_routing_layers -signal metal2-metal7 -clock metal4-metal7

pin_access
global_route -guide_file reports/04_route.guide -congestion_iterations 50 -verbose

estimate_parasitics -global_routing
global_route -start_incremental
repair_design
repair_timing -setup -hold -hold_margin 0.01 -max_buffer_percent 40
detailed_placement
global_route -end_incremental -guide_file reports/04_route.guide

detailed_route \
    -output_drc reports/04_route_drc.rpt \
    -droute_end_iter 40 \
    -verbose 1

puts "=================================================================="
puts " --- STAGE 6: Filler Insertion, Signoff STA & DEF/ODB Export ---"
puts "=================================================================="
set_placement_padding -global -left 0 -right 0
filler_placement {FILLCELL_X32 FILLCELL_X16 FILLCELL_X8 FILLCELL_X4 FILLCELL_X2 FILLCELL_X1}
global_connect
check_placement

estimate_parasitics -global_routing

report_design_area
report_tns                      >  reports/05_final_timing_summary.rpt
report_wns                      >> reports/05_final_timing_summary.rpt
report_worst_slack -max         >> reports/05_final_timing_summary.rpt
report_worst_slack -min         >> reports/05_final_timing_summary.rpt
report_clock_skew               >> reports/05_final_timing_summary.rpt

report_checks -path_delay max -fields {slew cap input_pins nets fanout} -format full_clock_expanded > reports/05_final_sta_setup.rpt
report_checks -path_delay min -fields {slew cap input_pins nets fanout} -format full_clock_expanded > reports/05_final_sta_hold.rpt
report_power > reports/05_final_power.rpt

write_db      out/PROCESSOR_PIPELINE.odb
write_def     out/PROCESSOR_PIPELINE.def
write_verilog out/PROCESSOR_PIPELINE_final.v
write_verilog -include_pwr_gnd out/PROCESSOR_PIPELINE_lvs.v
write_sdc     out/PROCESSOR_PIPELINE_final.sdc

puts ">>> OPENROAD NANGATE45 SUCCESS: DEF & ODB written to out/PROCESSOR_PIPELINE.def <<<"
exit
