#!/usr/bin/env bash
set -eo pipefail

WIN_OPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WIN_ROOT_DIR="$(cd "$WIN_OPT_DIR/.." && pwd)"
PDK_DIR="$HOME/pdk_nangate45/nangate45"
FAST_DIR="$HOME/riscv_nangate45_build"

if [ ! -d "$PDK_DIR" ]; then
    echo "=== Nangate45 PDK not found at $PDK_DIR; cloning sparse OpenROAD-flow-scripts ==="
    mkdir -p "$HOME/pdk_nangate45"
    git clone --depth 1 --filter=blob:none --sparse https://github.com/The-OpenROAD-Project/OpenROAD-flow-scripts.git "$HOME/pdk_nangate45/orfs_tmp"
    (cd "$HOME/pdk_nangate45/orfs_tmp" && git sparse-checkout set flow/platforms/nangate45)
    mv "$HOME/pdk_nangate45/orfs_tmp/flow/platforms/nangate45" "$PDK_DIR"
    rm -rf "$HOME/pdk_nangate45/orfs_tmp"
fi

echo "=== Preparing persistent ext4 build workspace at $FAST_DIR ==="
rm -rf "$FAST_DIR"
mkdir -p "$FAST_DIR/rtl"
cp "$WIN_ROOT_DIR"/rtl/*/*.v "$FAST_DIR/rtl/"
cp -r "$WIN_OPT_DIR/constraints" "$WIN_OPT_DIR/scripts" "$FAST_DIR/"

docker run --rm \
    --user "$(id -u):$(id -g)" \
    -v "$PDK_DIR:/pdk:ro" \
    -v "$FAST_DIR:/work" \
    -w /work \
    hpretl/iic-osic-tools:2025.12 --skip bash -c '
        set -eo pipefail
        mkdir -p out out/images reports save logs

        echo "=== [1/4] Running Yosys Synthesis (Nangate45 45nm CMOS) ==="
        yosys -c scripts/01_yosys_synth.tcl | tee logs/01_yosys.log

        echo "=== [2/4] Running OpenROAD Place & Route (Nangate45 45nm) ==="
        openroad -exit scripts/02_openroad_pnr.tcl | tee logs/02_openroad.log
        grep -E "IFP-|TAP-|PPL-|PDN-|GPL-00|GPL-10|Placement Analysis|displacement|HPWL" logs/02_openroad.log > reports/02_floorplan_placement.rpt || true
        grep -E "Design area|DPL-0001|DRT-0199|Total wire length =|Total number of vias" logs/02_openroad.log | tail -n 6 > reports/05_final_area.rpt || true

        echo "=== [3/4] Running KLayout DEF-to-GDSII Merge (FreePDK45) ==="
        klayout -zz -rm scripts/03_def2gds.py | tee logs/03_def2gds.log

        echo "=== [4/4] Exporting High-Resolution Layout PNGs ==="
        env QT_QPA_PLATFORM=offscreen IMG_STAGE=floorplan openroad -exit scripts/04_export_images.tcl > logs/04_or_images.log 2>&1 || true
        env QT_QPA_PLATFORM=offscreen IMG_STAGE=cts       openroad -exit scripts/04_export_images.tcl >> logs/04_or_images.log 2>&1 || true
        env QT_QPA_PLATFORM=offscreen IMG_STAGE=final     openroad -exit scripts/04_export_images.tcl >> logs/04_or_images.log 2>&1 || true
        python3 scripts/05_klayout_png.py > logs/05_klayout_png.log 2>&1 || true
    '

mkdir -p "$WIN_OPT_DIR/out" "$WIN_OPT_DIR/reports" "$WIN_OPT_DIR/logs"
cp -rf "$FAST_DIR/out/"*     "$WIN_OPT_DIR/out/"
cp -rf "$FAST_DIR/reports/"* "$WIN_OPT_DIR/reports/"
cp -rf "$FAST_DIR/logs/"*    "$WIN_OPT_DIR/logs/"
rm -rf "$FAST_DIR"
echo ">>> COMPLETE! Nangate45 45nm GDSII & ODB ready in $WIN_OPT_DIR/out/ <<<"
