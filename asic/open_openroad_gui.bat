@echo off
chcp 65001 >nul
echo ============================================================================
echo   MO GIAO DIEN OPENROAD GUI (RISC-V PIPELINE - NANGATE45 45nm)
echo ============================================================================
wsl.exe -d Ubuntu --cd "%~dp0" -- bash scripts/launch_openroad_gui.sh
pause
