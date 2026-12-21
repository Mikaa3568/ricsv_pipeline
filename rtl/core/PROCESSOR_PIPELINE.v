// ============================================================================
// PROCESSOR_PIPELINE.v - Top Module for 5-Stage Pipelined RISC-V RV32I Core
// ============================================================================
`timescale 1ns/1ps

module PROCESSOR_PIPELINE (
    input         clock,
    input         reset,
    output        zero,
    input  [4:0]  debug_reg_addr,
    output [31:0] debug_reg_data,
    output [31:0] debug_pc,
    output [31:0] debug_instruction,
    output        debug_stall,
    output        debug_branch_taken,
    output [31:0] debug_wb_data
);

    wire [31:0] if_pc;
    wire [31:0] if_instruction;
    wire        stall_pc;
    wire        ex_pc_src;
    wire [31:0] ex_pc_target;
    wire [31:0] wb_write_data;

    assign debug_pc           = if_pc;
    assign debug_instruction  = if_instruction;
    assign debug_stall        = stall_pc;
    assign debug_branch_taken = ex_pc_src;
    assign debug_wb_data      = wb_write_data;

    IFU_PIPELINE ifu_module (
        .clock          (clock),
        .reset          (reset),
        .stall          (stall_pc),
        .pc_src         (ex_pc_src),
        .pc_target      (ex_pc_target),
        .if_pc          (if_pc),
        .if_instruction (if_instruction)
    );

    DATAPATH_PIPELINE datapath_module (
        .clock          (clock),
        .reset          (reset),
        .if_instruction (if_instruction),
        .if_pc          (if_pc),
        .stall_pc       (stall_pc),
        .ex_pc_src      (ex_pc_src),
        .ex_pc_target   (ex_pc_target),
        .wb_write_data  (wb_write_data),
        .zero_flag      (zero),
        .debug_reg_num  (debug_reg_addr),
        .debug_reg_data (debug_reg_data)
    );

endmodule


// ============================================================================
// IFU_PIPELINE - Instruction Fetch Unit (Shared +4 Incrementer & Clock Enable)
// ============================================================================
module IFU_PIPELINE (
    input         clock,
    input         reset,
    input         stall,
    input         pc_src,
    input  [31:0] pc_target,
    output [31:0] if_pc,
    output [31:0] if_instruction
);

    reg  [31:1] pc_q;
    wire [31:1] pc_plus_4_w = {pc_q[31:2] + 30'd1, pc_q[1]};

    assign if_pc = {pc_q, 1'b0};

    INST_MEM instr_mem (
        .PC               (if_pc),
        .reset            (reset),
        .Instruction_Code (if_instruction)
    );

    always @(posedge clock or posedge reset) begin
        if (reset)
            pc_q <= 31'd0;
        else if (!stall)
            pc_q <= pc_src ? pc_target[31:1] : pc_plus_4_w;
    end

endmodule
