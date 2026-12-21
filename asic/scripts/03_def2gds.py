# -*- coding: utf-8 -*-
"""
03_def2gds.py - Merge OpenROAD DEF with NangateOpenCellLibrary.gds using klayout -zz
Matches FreePDK45.lyt layer mapping and aligns DEF DBU (0.0005 um) to GDS DBU (0.0001 um).
"""
import sys
import pya

pdk_dir  = "/pdk"
def_file = "out/PROCESSOR_PIPELINE.def"
out_gds  = "out/PROCESSOR_PIPELINE_NANGATE45.gds"
design_name = "PROCESSOR_PIPELINE"

tech = pya.Technology()
tech.load(f"{pdk_dir}/FreePDK45.lyt")
opt = tech.load_layout_options
lefdef = opt.lefdef_config
lefdef.dbu = 0.0005
lefdef.read_all_layers = True
lefdef.produce_net_names = True
lefdef.produce_inst_names = True
lefdef.produce_cell_outlines = True
lefdef.cell_outline_layer = "OUTLINE"
lefdef.produce_via_geometry = True
lefdef.produce_pins = True
lefdef.pins_suffix = ".PIN"
lefdef.pins_datatype = 2
lefdef.produce_labels = True
lefdef.labels_suffix = ".LABEL"
lefdef.labels_datatype = 1
lefdef.produce_routing = True
lefdef.routing_suffix = ""
lefdef.routing_datatype = 0
lefdef.lef_files = [
    f"{pdk_dir}/lef/NangateOpenCellLibrary.tech.lef",
    f"{pdk_dir}/lef/NangateOpenCellLibrary.macro.mod.lef",
]

print(f"[KLayout] Reading DEF: {def_file}", flush=True)
ly = pya.Layout()
ly.dbu = 0.0005
ly.read(def_file, opt)

top = ly.cell(design_name)
if top is None:
    print(f"ERROR: Top cell {design_name} not found in DEF!", file=sys.stderr)
    sys.exit(1)

print(f"[KLayout] DEF loaded: dbu={ly.dbu}, top.dbbox={top.dbbox()}", flush=True)

# Scale integer database units cleanly x5: 0.0005 um -> 0.0001 um (matches Nangate45 GDS)
ly.transform(pya.ICplxTrans(5))
ly.dbu = 0.0001

std_gds = f"{pdk_dir}/gds/NangateOpenCellLibrary.gds"
print(f"[KLayout] Loading Standard-Cell GDS: {std_gds}", flush=True)
ly_std = pya.Layout()
ly_std.read(std_gds)

if abs(ly_std.dbu - ly.dbu) > 1e-9:
    print(f"ERROR: DBU mismatch! DEF scaled dbu={ly.dbu}, STD GDS dbu={ly_std.dbu}", file=sys.stderr)
    sys.exit(1)

layer_map_std = {}
for src_li in ly_std.layer_indexes():
    info = ly_std.get_info(src_li)
    # Skip non-physical Nangate copyright metadata text (63/63) that overflows viewports
    if info.layer == 63 and info.datatype == 63:
        continue
    layer_map_std[src_li] = ly.layer(info)

replaced = 0
missing = []
for ci in top.called_cells():
    dst_cell = ly.cell(ci)
    if dst_cell.name.startswith("VIA_") or dst_cell.name.endswith("_DEF_FILL"):
        continue
    src_cell = ly_std.cell(dst_cell.name)
    if src_cell is None:
        missing.append(dst_cell.name)
        continue
    dst_cell.clear_shapes()
    for src_li, dst_li in layer_map_std.items():
        dst_cell.shapes(dst_li).insert(src_cell.shapes(src_li))
    replaced += 1

print(f"[KLayout] REPLACED stdcells: {replaced}, MISSING stdcells: {len(missing)}", flush=True)
if missing:
    print(f"ERROR: Missing GDS definitions for cells: {missing}", file=sys.stderr)
    sys.exit(1)

top_names = [c.name for c in ly.top_cells()]
dff_cell = ly.cell("DFFR_X1")
dff_bbox = dff_cell.dbbox() if dff_cell else None
print(f"[KLayout] FINAL top dbbox: {top.dbbox()}", flush=True)
print(f"[KLayout] top cells ({len(top_names)}): {top_names}", flush=True)
print(f"[KLayout] DFFR_X1 dbbox: {dff_bbox}", flush=True)

if len(top_names) != 1 or top_names[0] != design_name:
    print(f"ERROR: Unexpected orphan/top cells detected: {top_names}", file=sys.stderr)
    sys.exit(1)

ly.write(out_gds)
print(f">>> [KLAYOUT NANGATE45 SUCCESS] Final GDSII written to {out_gds} <<<", flush=True)
