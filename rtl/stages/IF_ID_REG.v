// ============================================================================
// IF_ID_REG.v - Pipeline Register between IF and ID Stages
// ============================================================================
`timescale 1ns/1ps

module IF_ID_REG (
    input             clock,
    input             reset,
    input             stall,
    input             flush,
    input      [31:0] if_pc,
    input      [31:0] if_instruction,
    output     [31:0] id_pc,
    output reg [31:0] id_instruction
);

    localparam NOP_INSTR = 32'h0000_0013;
    reg [31:1] id_pc_q;

    assign id_pc = {id_pc_q, 1'b0};

    always @(posedge clock or posedge reset) begin
        if (reset) begin
            id_pc_q        <= 31'd0;
            id_instruction <= NOP_INSTR;
        end
        else if (flush) begin
            id_pc_q        <= 31'd0;
            id_instruction <= NOP_INSTR;
        end
        else if (!stall) begin
            id_pc_q        <= if_pc[31:1];
            id_instruction <= if_instruction;
        end
    end

endmodule
