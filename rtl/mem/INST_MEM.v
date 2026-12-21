// ============================================================================
// INST_MEM.v - Synthesizable Combinational Instruction ROM (RV32I Test Suite)
// ============================================================================
`timescale 1ns/1ps

module INST_MEM (
    input      [31:0] PC,
    input             reset,
    output reg [31:0] Instruction_Code
);

    localparam NOP_INSTR = 32'h0000_0013;

    always @(*) begin
        if (|PC[31:12]) begin
            Instruction_Code = NOP_INSTR;
        end
        else begin
            case (PC[11:2])
                10'd0:   Instruction_Code = 32'h00200093; // addi x1, x0, 2
                10'd1:   Instruction_Code = 32'h00300113; // addi x2, x0, 3
                10'd2:   Instruction_Code = 32'h002081b3; // add  x3, x1, x2
                10'd3:   Instruction_Code = 32'h40208233; // sub  x4, x1, x2
                10'd4:   Instruction_Code = 32'h0020f2b3; // and  x5, x1, x2
                10'd5:   Instruction_Code = 32'h0020e333; // or   x6, x1, x2
                10'd6:   Instruction_Code = 32'h0020c3b3; // xor  x7, x1, x2
                10'd7:   Instruction_Code = 32'h00209433; // sll  x8, x1, x2
                10'd8:   Instruction_Code = 32'h001124b3; // slt  x9, x2, x1
                10'd9:   Instruction_Code = 32'h00302023; // sw   x3, 0(x0)
                10'd10:  Instruction_Code = 32'h00002503; // lw   x10, 0(x0)
                10'd11:  Instruction_Code = 32'h001505b3; // add  x11, x10, x1
                10'd12:  Instruction_Code = 32'h12300613; // addi x12, x0, 0x123
                10'd13:  Instruction_Code = 32'h00c01223; // sh   x12, 4(x0)
                10'd14:  Instruction_Code = 32'h00405683; // lhu  x13, 4(x0)
                10'd15:  Instruction_Code = 32'h00000713; // addi x14, x0, 0
                10'd16:  Instruction_Code = 32'h00100793; // addi x15, x0, 1
                10'd17:  Instruction_Code = 32'h00500813; // addi x16, x0, 5
                10'd18:  Instruction_Code = 32'h00f708b3; // add  x17, x14, x15
                10'd19:  Instruction_Code = 32'h00078713; // add  x14, x15, x0
                10'd20:  Instruction_Code = 32'h00088793; // add  x15, x17, x0
                10'd21:  Instruction_Code = 32'hfff80813; // addi x16, x16, -1
                10'd22:  Instruction_Code = 32'hfe0818e3; // bne  x16, x0, -16
                10'd23:  Instruction_Code = 32'h06400913; // addi x18, x0, 100
                10'd24:  Instruction_Code = 32'h00000063; // beq  x0, x0, 0
                default: Instruction_Code = NOP_INSTR;
            endcase
        end
    end

endmodule
