@echo off
chcp 65001 >nul
title Mo Phong Song GTKWave - RISC-V 5-Stage Pipeline
cd /d "%~dp0"

echo ============================================================================
echo   BIEN DICH ICARUS VERILOG VA MO DANG SONG GTKWAVE (RISC-V RV32I PIPELINE)
echo ============================================================================

iverilog -o sim_pipeline.vvp ^
    ..\rtl\core\PROCESSOR_PIPELINE.v ..\rtl\core\DATAPATH_PIPELINE.v ^
    ..\rtl\stages\IF_ID_REG.v ..\rtl\stages\ID_EX_REG.v ..\rtl\stages\EX_MEM_REG.v ..\rtl\stages\MEM_WB_REG.v ^
    ..\rtl\units\ALU.v ..\rtl\units\CONTROL.v ..\rtl\units\IMM_GEN.v ..\rtl\units\REG_FILE.v ^
    ..\rtl\units\FORWARDING_UNIT.v ..\rtl\units\HAZARD_DETECTION.v ^
    ..\rtl\mem\INST_MEM.v ..\rtl\mem\DATA_MEM.v ^
    PROCESSOR_PIPELINE_tb.v

if %errorlevel% neq 0 (
    echo [LOI] Bien dich Verilog that bai!
    pause
    exit /b 1
)

vvp sim_pipeline.vvp
del /q sim_pipeline.vvp 2>nul

echo.
echo Dang mo cua so dang song GTKWave...
start "" gtkwave processor_pipeline_wave.vcd pipeline_wave.gtkw
echo.
pause
