# ============================================================================
# run_sim.do - ModelSim Automated Compilation & 5-Stage Waveform Script
# ============================================================================

if {![file exists "../rtl/units/ALU.v"]} {
    cd "d:/hoctap/ki 7/do_an_thiet_ke_1/Risc_v_Pipeline/tb"
}

quit -sim
transcript on

if {![file exists work]} {
    vlib work
}
vmap work work

# 1. Compile RTL & Testbench
vlog -vlog01compat -work work \
    ../rtl/core/PROCESSOR_PIPELINE.v ../rtl/core/DATAPATH_PIPELINE.v \
    ../rtl/stages/IF_ID_REG.v ../rtl/stages/ID_EX_REG.v ../rtl/stages/EX_MEM_REG.v ../rtl/stages/MEM_WB_REG.v \
    ../rtl/units/ALU.v ../rtl/units/CONTROL.v ../rtl/units/IMM_GEN.v ../rtl/units/REG_FILE.v \
    ../rtl/units/FORWARDING_UNIT.v ../rtl/units/HAZARD_DETECTION.v \
    ../rtl/mem/INST_MEM.v ../rtl/mem/DATA_MEM.v \
    PROCESSOR_PIPELINE_tb.v

# 2. Launch Simulation with Signal Visibility
vsim -voptargs="+acc" work.PROCESSOR_PIPELINE_tb

# 3. Configure Color-Coded 5-Stage Pipeline Waveform
view wave
catch {delete wave *}

add wave -noupdate -divider {1. CLOCK & RESET}
add wave -noupdate -color yellow  -radix binary      -label {Clock (100MHz)} /PROCESSOR_PIPELINE_tb/clock
add wave -noupdate -color magenta -radix binary      -label {Reset}          /PROCESSOR_PIPELINE_tb/reset
add wave -noupdate -color cyan    -radix unsigned    -label {Cycle}          /PROCESSOR_PIPELINE_tb/cycle_cnt

add wave -noupdate -divider {2. IF STAGE (FETCH)}
add wave -noupdate -color cyan    -radix hexadecimal -label {IF_PC}          /PROCESSOR_PIPELINE_tb/debug_pc
add wave -noupdate -color orange  -radix hexadecimal -label {IF_Instruction} /PROCESSOR_PIPELINE_tb/debug_instruction
add wave -noupdate -color red     -radix binary      -label {Stall_PC}       /PROCESSOR_PIPELINE_tb/debug_stall

add wave -noupdate -divider {3. ID STAGE (DECODE & HAZARD)}
add wave -noupdate -color cyan    -radix hexadecimal -label {ID_PC}          /PROCESSOR_PIPELINE_tb/uut/datapath_module/id_pc
add wave -noupdate -color orange  -radix hexadecimal -label {ID_Instruction} /PROCESSOR_PIPELINE_tb/uut/datapath_module/id_instruction
add wave -noupdate -color white   -radix unsigned    -label {ID_rs1}         /PROCESSOR_PIPELINE_tb/uut/datapath_module/id_rs1
add wave -noupdate -color white   -radix unsigned    -label {ID_rs2}         /PROCESSOR_PIPELINE_tb/uut/datapath_module/id_rs2
add wave -noupdate -color white   -radix unsigned    -label {ID_rd}          /PROCESSOR_PIPELINE_tb/uut/datapath_module/id_rd
add wave -noupdate -color yellow  -radix signed      -label {ID_Imm}         /PROCESSOR_PIPELINE_tb/uut/datapath_module/id_imm

add wave -noupdate -divider {4. EX STAGE (ALU, FORWARDING & BRANCH)}
add wave -noupdate -color green   -radix binary      -label {Forward_A}      /PROCESSOR_PIPELINE_tb/uut/datapath_module/forward_a
add wave -noupdate -color green   -radix binary      -label {Forward_B}      /PROCESSOR_PIPELINE_tb/uut/datapath_module/forward_b
add wave -noupdate -color white   -radix signed      -label {ALU_In1}        /PROCESSOR_PIPELINE_tb/uut/datapath_module/ex_alu_in1
add wave -noupdate -color white   -radix signed      -label {ALU_In2}        /PROCESSOR_PIPELINE_tb/uut/datapath_module/ex_alu_in2
add wave -noupdate -color yellow  -radix signed      -label {ALU_Result}     /PROCESSOR_PIPELINE_tb/uut/datapath_module/ex_alu_result
add wave -noupdate -color gray    -radix binary      -label {Zero_Flag}      /PROCESSOR_PIPELINE_tb/zero
add wave -noupdate -color green   -radix binary      -label {Branch_Taken}   /PROCESSOR_PIPELINE_tb/debug_branch_taken
add wave -noupdate -color cyan    -radix hexadecimal -label {Branch_Target}  /PROCESSOR_PIPELINE_tb/uut/ex_pc_target

add wave -noupdate -divider {5. MEM STAGE (DATA MEMORY)}
add wave -noupdate -color magenta -radix binary      -label {MemRead}        /PROCESSOR_PIPELINE_tb/uut/datapath_module/mem_memread
add wave -noupdate -color magenta -radix binary      -label {MemWrite}       /PROCESSOR_PIPELINE_tb/uut/datapath_module/mem_memwrite
add wave -noupdate -color cyan    -radix hexadecimal -label {Mem_Addr}       /PROCESSOR_PIPELINE_tb/uut/datapath_module/mem_alu_result
add wave -noupdate -color orange  -radix hexadecimal -label {Mem_WriteData}  /PROCESSOR_PIPELINE_tb/uut/datapath_module/mem_store_data
add wave -noupdate -color green   -radix hexadecimal -label {Mem_ReadData}   /PROCESSOR_PIPELINE_tb/uut/datapath_module/mem_read_data

add wave -noupdate -divider {6. WB STAGE (WRITE-BACK)}
add wave -noupdate -color green   -radix binary      -label {WB_RegWrite}    /PROCESSOR_PIPELINE_tb/uut/datapath_module/wb_regwrite
add wave -noupdate -color white   -radix unsigned    -label {WB_rd}          /PROCESSOR_PIPELINE_tb/uut/datapath_module/wb_rd
add wave -noupdate -color yellow  -radix signed      -label {WB_WriteData}   /PROCESSOR_PIPELINE_tb/debug_wb_data

add wave -noupdate -divider {7. REGISTER SWEEP & KEY ARCHITECTURAL REGS}
add wave -noupdate -color cyan    -radix unsigned    -label {Debug_Reg_Addr} /PROCESSOR_PIPELINE_tb/debug_reg_addr
add wave -noupdate -color yellow  -radix signed      -label {Debug_Reg_Data} /PROCESSOR_PIPELINE_tb/debug_reg_data
add wave -noupdate -color white   -radix signed      -label {x1 (5)}         {/PROCESSOR_PIPELINE_tb/uut/datapath_module/reg_file/reg_memory[1]}
add wave -noupdate -color white   -radix signed      -label {x2 (3)}         {/PROCESSOR_PIPELINE_tb/uut/datapath_module/reg_file/reg_memory[2]}
add wave -noupdate -color yellow  -radix signed      -label {x3 (8 - Fwd)}   {/PROCESSOR_PIPELINE_tb/uut/datapath_module/reg_file/reg_memory[3]}
add wave -noupdate -color green   -radix signed      -label {x10 (8 - LW)}   {/PROCESSOR_PIPELINE_tb/uut/datapath_module/reg_file/reg_memory[10]}
add wave -noupdate -color red     -radix signed      -label {x11 (13-Stall)} {/PROCESSOR_PIPELINE_tb/uut/datapath_module/reg_file/reg_memory[11]}
add wave -noupdate -color orange  -radix hexadecimal -label {x13 (0x123)}    {/PROCESSOR_PIPELINE_tb/uut/datapath_module/reg_file/reg_memory[13]}
add wave -noupdate -color cyan    -radix signed      -label {x16 (LoopCnt)}  {/PROCESSOR_PIPELINE_tb/uut/datapath_module/reg_file/reg_memory[16]}
add wave -noupdate -color green   -radix signed      -label {x17 (Fib=8)}    {/PROCESSOR_PIPELINE_tb/uut/datapath_module/reg_file/reg_memory[17]}
add wave -noupdate -color yellow  -radix signed      -label {x18 (Done=100)} {/PROCESSOR_PIPELINE_tb/uut/datapath_module/reg_file/reg_memory[18]}

configure wave -namecolwidth 210
configure wave -valuecolwidth 100
configure wave -timelineunits ns

# 4. Run Full Self-Checking Simulation
run -all
wave zoom full
