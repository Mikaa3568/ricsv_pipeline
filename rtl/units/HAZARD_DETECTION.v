// ============================================================================
// HAZARD_DETECTION.v - Load-Use Stall & Control Hazard Flush Logic
// ============================================================================
`timescale 1ns/1ps

module HAZARD_DETECTION (
    input  [4:0] id_ex_rd,
    input        id_ex_memread,
    input  [4:0] if_id_rs1,
    input  [4:0] if_id_rs2,
    input  [6:0] if_id_opcode,
    input        branch_taken_ex,
    output       stall_pc,
    output       stall_if_id,
    output       flush_if_id,
    output       flush_id_ex
);

    wire uses_rs2 = (if_id_opcode == 7'b0110011) |
                    (if_id_opcode == 7'b0100011) |
                    (if_id_opcode == 7'b1100011);

    wire uses_rs1 = (if_id_opcode != 7'b0110111) &
                    (if_id_opcode != 7'b0010111) &
                    (if_id_opcode != 7'b1101111);

    wire load_use = id_ex_memread & (|id_ex_rd) &
                    ((uses_rs1 & (id_ex_rd == if_id_rs1)) |
                     (uses_rs2 & (id_ex_rd == if_id_rs2)));

    assign flush_if_id = branch_taken_ex;
    assign stall_pc    = ~branch_taken_ex & load_use;
    assign stall_if_id = ~branch_taken_ex & load_use;
    assign flush_id_ex = branch_taken_ex | load_use;

endmodule
