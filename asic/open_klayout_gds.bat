@echo off
chcp 65001 >nul
echo ============================================================================
echo   MO BAN VE GDSII TRONG KLAYOUT (RISC-V PIPELINE - NANGATE45 45nm)
echo ============================================================================
wsl.exe -d Ubuntu --cd "%~dp0" -- bash scripts/launch_klayout_gds.sh
pause
