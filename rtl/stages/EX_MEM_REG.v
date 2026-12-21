// ============================================================================
// EX_MEM_REG.v - Pipeline Register between EX and MEM Stages
// ============================================================================
`timescale 1ns/1ps

module EX_MEM_REG (
    input             clock,
    input             reset,
    input             ex_regwrite,
    input             ex_memread,
    input             ex_memwrite,
    input      [31:0] ex_alu_result,
    input      [31:0] ex_write_data,
    input      [4:0]  ex_rs2,
    input      [4:0]  ex_rd,
    input      [2:0]  ex_funct3,
    output reg        mem_regwrite,
    output reg        mem_memread,
    output reg        mem_memwrite,
    output reg [31:0] mem_alu_result,
    output reg [31:0] mem_write_data,
    output reg [4:0]  mem_rs2,
    output reg [4:0]  mem_rd,
    output reg [2:0]  mem_funct3
);

    always @(posedge clock or posedge reset) begin
        if (reset) begin
            mem_regwrite   <= 1'b0;
            mem_memread    <= 1'b0;
            mem_memwrite   <= 1'b0;
            mem_alu_result <= 32'd0;
            mem_rd         <= 5'd0;
        end
        else begin
            mem_regwrite   <= ex_regwrite;
            mem_memread    <= ex_memread;
            mem_memwrite   <= ex_memwrite;
            mem_alu_result <= ex_alu_result;
            mem_rd         <= ex_rd;
        end
    end

    always @(posedge clock) begin
        mem_write_data <= ex_write_data;
        mem_rs2        <= ex_rs2;
        mem_funct3     <= ex_funct3;
    end

endmodule
