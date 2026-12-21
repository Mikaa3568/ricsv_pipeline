# -*- coding: utf-8 -*-
"""
05_klayout_png.py - Render full-chip & zoomed 45nm GDSII images via klayout.lay
"""
import os
import klayout.lay as lay
import klayout.db as db

lyp_file = "/pdk/FreePDK45.lyp"
gds_file = "out/PROCESSOR_PIPELINE_NANGATE45.gds"
os.makedirs("out/images", exist_ok=True)

lv = lay.LayoutView()
lv.load_layout(gds_file, 0)
lv.load_layer_props(lyp_file)
lv.max_hier()
lv.zoom_fit()

lv.save_image("out/images/04_klayout_gds_full.png", 2400, 2400)

bbox = lv.box()
cx = (bbox.left + bbox.right) * 0.5
cy = (bbox.bottom + bbox.top) * 0.5
span = (bbox.right - bbox.left) * 0.10
lv.zoom_box(db.DBox(cx - span, cy - span, cx + span, cy + span))
lv.save_image("out/images/05_klayout_gds_zoom_detail.png", 2000, 2000)

print(">>> [KLAYOUT PNG SUCCESS] Saved 45nm GDSII images to out/images/ <<<", flush=True)
