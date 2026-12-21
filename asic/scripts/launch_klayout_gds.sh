#!/usr/bin/env bash
set -e
OPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PDK_DIR="$HOME/pdk_nangate45/nangate45"
X11_DIR="/mnt/wslg/.X11-unix"
[ -d "$X11_DIR" ] || X11_DIR="/tmp/.X11-unix"

docker run --rm \
    --user "$(id -u):$(id -g)" \
    -e DISPLAY=":0" \
    -e QT_X11_NO_MITSHM=1 \
    -v "$X11_DIR:/tmp/.X11-unix" \
    -v "$PDK_DIR:/pdk:ro" \
    -v "$OPT_DIR:/work" \
    -w /work \
    hpretl/iic-osic-tools:2025.12 --skip klayout -l /pdk/FreePDK45.lyp out/PROCESSOR_PIPELINE_NANGATE45.gds
