// ============================================================================
// REG_FILE.v - 31x32 Physical Register File (x0 Hardwired to 0, WB-to-ID Bypass)
// ============================================================================
`timescale 1ns/1ps

module REG_FILE (
    input         clock,
    input         reset,
    input         regwrite,
    input  [4:0]  read_reg_num1,
    input  [4:0]  read_reg_num2,
    input  [4:0]  write_reg,
    input  [31:0] write_data,
    output [31:0] read_data1,
    output [31:0] read_data2,
    input  [4:0]  debug_reg_num,
    output [31:0] debug_reg_data
);

    reg [31:0] reg_memory [1:31];
    integer k;

    wire wb_en = regwrite & (|write_reg);

    always @(posedge clock or posedge reset) begin
        if (reset) begin
            for (k = 1; k < 32; k = k + 1)
                reg_memory[k] <= 32'd0;
        end
        else if (wb_en) begin
            reg_memory[write_reg] <= write_data;
        end
    end

    assign read_data1     = (read_reg_num1 == 5'd0) ? 32'd0 :
                            (wb_en && (write_reg == read_reg_num1)) ? write_data :
                            reg_memory[read_reg_num1];

    assign read_data2     = (read_reg_num2 == 5'd0) ? 32'd0 :
                            (wb_en && (write_reg == read_reg_num2)) ? write_data :
                            reg_memory[read_reg_num2];

    assign debug_reg_data = (debug_reg_num == 5'd0) ? 32'd0 :
                            (wb_en && (write_reg == debug_reg_num)) ? write_data :
                            reg_memory[debug_reg_num];

endmodule
