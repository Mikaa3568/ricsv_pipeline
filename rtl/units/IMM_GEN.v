// ============================================================================
// IMM_GEN.v - Immediate Generator for RISC-V RV32I (I/S/B/U/J Formats)
// ============================================================================
`timescale 1ns/1ps

module IMM_GEN (
    input      [31:0] instruction,
    output reg [31:0] imm_ext
);

    wire sign = instruction[31];

    always @(*) begin
        case (instruction[6:0])
            7'b0010011,
            7'b0000011,
            7'b1100111: imm_ext = {{20{sign}}, instruction[31:20]};                                            // I-type
            7'b0100011: imm_ext = {{20{sign}}, instruction[31:25], instruction[11:7]};                         // S-type
            7'b1100011: imm_ext = {{20{sign}}, instruction[7], instruction[30:25], instruction[11:8], 1'b0};   // B-type
            7'b0110111,
            7'b0010111: imm_ext = {instruction[31:12], 12'd0};                                                 // U-type
            7'b1101111: imm_ext = {{12{sign}}, instruction[19:12], instruction[20], instruction[30:21], 1'b0}; // J-type
            default:    imm_ext = 32'd0;
        endcase
    end

endmodule
