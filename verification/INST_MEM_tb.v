// ============================================================================
// INST_MEM_tb.v - Verification Instruction ROM (loads +HEX_FILE=... via $readmemh)
// ============================================================================
`timescale 1ns/1ps

module INST_MEM (
    input      [31:0] PC,
    input             reset,
    output reg [31:0] Instruction_Code
);

    localparam NOP_INSTR = 32'h0000_0013;
    reg [31:0] rom [0:1023];
    reg [1023:0] hex_file;
    integer idx;

    initial begin
        for (idx = 0; idx < 1024; idx = idx + 1)
            rom[idx] = NOP_INSTR;
        if ($value$plusargs("HEX_FILE=%s", hex_file)) begin
            $readmemh(hex_file, rom);
        end
    end

    always @(*) begin
        if (|PC[31:12])
            Instruction_Code = NOP_INSTR;
        else
            Instruction_Code = rom[PC[11:2]];
    end

endmodule
