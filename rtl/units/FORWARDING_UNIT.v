// ============================================================================
// FORWARDING_UNIT.v - Data Forwarding Logic for EX ALU & MEM Store Paths
// ============================================================================
`timescale 1ns/1ps

module FORWARDING_UNIT (
    input  [4:0] id_ex_rs1,
    input  [4:0] id_ex_rs2,
    input  [4:0] ex_mem_rs2,
    input  [4:0] ex_mem_rd,
    input        ex_mem_regwrite,
    input  [4:0] mem_wb_rd,
    input        mem_wb_regwrite,
    output [1:0] forward_a,
    output [1:0] forward_b,
    output       forward_mem_data
);

    wire ex_fwd_en = ex_mem_regwrite & (|ex_mem_rd);
    wire wb_fwd_en = mem_wb_regwrite & (|mem_wb_rd);

    assign forward_a = (ex_fwd_en && (ex_mem_rd == id_ex_rs1)) ? 2'b10 :
                       (wb_fwd_en && (mem_wb_rd == id_ex_rs1)) ? 2'b01 : 2'b00;

    assign forward_b = (ex_fwd_en && (ex_mem_rd == id_ex_rs2)) ? 2'b10 :
                       (wb_fwd_en && (mem_wb_rd == id_ex_rs2)) ? 2'b01 : 2'b00;

    assign forward_mem_data = wb_fwd_en && (mem_wb_rd == ex_mem_rs2);

endmodule
