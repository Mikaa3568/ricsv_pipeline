// ============================================================================
// ID_EX_REG.v - Pipeline Register between ID and EX Stages (Split Ctrl/Data)
// ============================================================================
`timescale 1ns/1ps

module ID_EX_REG (
    input             clock,
    input             reset,
    input             flush,
    input             id_regwrite,
    input             id_memread,
    input             id_memwrite,
    input             id_branch,
    input             id_jump,
    input             id_jalr,
    input             id_alusrc,
    input             id_auipc,
    input      [3:0]  id_alu_control,
    input      [31:0] id_pc,
    input      [31:0] id_read_data1,
    input      [31:0] id_read_data2,
    input      [31:0] id_imm,
    input      [2:0]  id_funct3,
    input      [4:0]  id_rs1,
    input      [4:0]  id_rs2,
    input      [4:0]  id_rd,
    output reg        ex_regwrite,
    output reg        ex_memread,
    output reg        ex_memwrite,
    output reg        ex_branch,
    output reg        ex_jump,
    output reg        ex_jalr,
    output reg        ex_alusrc,
    output reg        ex_auipc,
    output reg [3:0]  ex_alu_control,
    output     [31:0] ex_pc,
    output reg [31:0] ex_read_data1,
    output reg [31:0] ex_read_data2,
    output reg [31:0] ex_imm,
    output reg [2:0]  ex_funct3,
    output reg [4:0]  ex_rs1,
    output reg [4:0]  ex_rs2,
    output reg [4:0]  ex_rd
);

    localparam ALU_ZERO = 4'b1100;
    reg [31:1] ex_pc_q;

    assign ex_pc = {ex_pc_q, 1'b0};

    always @(posedge clock or posedge reset) begin
        if (reset) begin
            ex_regwrite    <= 1'b0;
            ex_memread     <= 1'b0;
            ex_memwrite    <= 1'b0;
            ex_branch      <= 1'b0;
            ex_jump        <= 1'b0;
            ex_jalr        <= 1'b0;
            ex_alusrc      <= 1'b0;
            ex_auipc       <= 1'b0;
            ex_alu_control <= ALU_ZERO;
            ex_rd          <= 5'd0;
        end
        else if (flush) begin
            ex_regwrite    <= 1'b0;
            ex_memread     <= 1'b0;
            ex_memwrite    <= 1'b0;
            ex_branch      <= 1'b0;
            ex_jump        <= 1'b0;
            ex_jalr        <= 1'b0;
            ex_alusrc      <= 1'b0;
            ex_auipc       <= 1'b0;
            ex_alu_control <= ALU_ZERO;
            ex_rd          <= 5'd0;
        end
        else begin
            ex_regwrite    <= id_regwrite;
            ex_memread     <= id_memread;
            ex_memwrite    <= id_memwrite;
            ex_branch      <= id_branch;
            ex_jump        <= id_jump;
            ex_jalr        <= id_jalr;
            ex_alusrc      <= id_alusrc;
            ex_auipc       <= id_auipc;
            ex_alu_control <= id_alu_control;
            ex_rd          <= id_rd;
        end
    end

    always @(posedge clock) begin
        if (!flush) begin
            ex_pc_q       <= id_pc[31:1];
            ex_read_data1 <= id_read_data1;
            ex_read_data2 <= id_read_data2;
            ex_imm        <= id_imm;
            ex_funct3     <= id_funct3;
            ex_rs1        <= id_rs1;
            ex_rs2        <= id_rs2;
        end
    end

endmodule
