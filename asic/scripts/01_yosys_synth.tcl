# ============================================================================
# 01_yosys_synth.tcl - Yosys Logic Synthesis targeting Nangate45 (45nm CMOS)
# Reads modular optimized RTL directly from project root
# ============================================================================
yosys -import

set lib_file "/pdk/lib/NangateOpenCellLibrary_typical.lib"
set dont_use "-dont_use TAPCELL_X1 -dont_use FILLCELL_X1 -dont_use FILLCELL_X2 -dont_use FILLCELL_X4 -dont_use FILLCELL_X8 -dont_use FILLCELL_X16 -dont_use FILLCELL_X32 -dont_use AOI211_X1 -dont_use OAI211_X1"

read_liberty -lib $lib_file
read_verilog \
    rtl/PROCESSOR_PIPELINE.v \
    rtl/DATAPATH_PIPELINE.v \
    rtl/IF_ID_REG.v \
    rtl/ID_EX_REG.v \
    rtl/EX_MEM_REG.v \
    rtl/MEM_WB_REG.v \
    rtl/FORWARDING_UNIT.v \
    rtl/HAZARD_DETECTION.v \
    rtl/ALU.v \
    rtl/CONTROL.v \
    rtl/REG_FILE.v \
    rtl/IMM_GEN.v \
    rtl/INST_MEM.v \
    rtl/DATA_MEM.v

hierarchy -check -top PROCESSOR_PIPELINE
synth -top PROCESSOR_PIPELINE -flatten

dfflibmap -liberty $lib_file {*}$dont_use
abc -liberty $lib_file {*}$dont_use -D 2000

hilomap -hicell LOGIC1_X1 Z -locell LOGIC0_X1 Z
splitnets
opt_clean -purge
insbuf -buf BUF_X1 A Z
opt_clean -purge

tee -o reports/01_yosys_check.rpt check
tee -o reports/01_yosys_stat.rpt stat -liberty $lib_file

write_verilog -noattr -noexpr -nohex -nodec out/PROCESSOR_PIPELINE_synth.v
puts ">>> YOSYS NANGATE45 SUCCESS: Netlist written to out/PROCESSOR_PIPELINE_synth.v <<<"
