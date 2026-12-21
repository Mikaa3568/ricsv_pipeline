# ============================================================================
# view_openroad_gui.tcl - Load completed 45nm ASIC database into OpenROAD GUI
# ============================================================================
set pdk_dir "/pdk"
read_liberty "${pdk_dir}/lib/NangateOpenCellLibrary_typical.lib"
read_lef "${pdk_dir}/lef/NangateOpenCellLibrary.tech.lef"
read_lef "${pdk_dir}/lef/NangateOpenCellLibrary.macro.mod.lef"

puts ">>> Loading routed 45nm database: out/PROCESSOR_PIPELINE.odb ..."
read_db out/PROCESSOR_PIPELINE.odb
read_sdc out/PROCESSOR_PIPELINE_final.sdc
source "${pdk_dir}/setRC.tcl"
estimate_parasitics -global_routing

report_design_area
report_worst_slack -max
report_worst_slack -min

gui::fit
puts "============================================================================"
puts ">>> OPENROAD GUI DA MO THANH CONG! Hay kiem tra cua so OpenROAD tren Taskbar!"
puts ">>> (Terminal se giu trang thai cho den khi ban dong cua so OpenROAD GUI)"
puts "============================================================================"
