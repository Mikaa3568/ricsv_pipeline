# ============================================================================
# 04_export_images.tcl - Export high-res Nangate45 layout PNGs via OpenROAD
# ============================================================================
set pdk_dir "/pdk"
read_liberty "${pdk_dir}/lib/NangateOpenCellLibrary_typical.lib"
read_lef "${pdk_dir}/lef/NangateOpenCellLibrary.tech.lef"
read_lef "${pdk_dir}/lef/NangateOpenCellLibrary.macro.mod.lef"

file mkdir out/images
set stage [expr {[info exists ::env(IMG_STAGE)] ? $::env(IMG_STAGE) : "final"}]

if {$stage eq "floorplan"} {
    read_db save/01_floorplan_pdn.odb
    save_image -resolution 0.06 out/images/01_floorplan_pdn.png
} elseif {$stage eq "cts"} {
    read_db save/03_cts.odb
    read_sdc constraints/riscv_nangate45.sdc
    set_propagated_clock [all_clocks]
    save_image -resolution 0.06 out/images/02_placement_cts.png
} else {
    read_db out/PROCESSOR_PIPELINE.odb
    read_sdc out/PROCESSOR_PIPELINE_final.sdc
    save_image -resolution 0.05 out/images/03_final_routed_layout.png
}
exit
