// ============================================================================
// CONTROL.v - Unified Main & ALU Control Unit for RISC-V RV32I (37 Instructions)
// ============================================================================
`timescale 1ns/1ps

module CONTROL (
    input      [6:0] opcode,
    input      [2:0] funct3,
    input            funct7_b5,
    output reg       regwrite,
    output reg       memread,
    output reg       memwrite,
    output reg       branch,
    output reg       jump,
    output reg       jalr,
    output reg       alusrc,
    output reg       auipc,
    output reg [3:0] alu_control
);

    localparam ALU_AND  = 4'b0000,
               ALU_OR   = 4'b0001,
               ALU_ADD  = 4'b0010,
               ALU_SLT  = 4'b0100,
               ALU_SLTU = 4'b0101,
               ALU_SUB  = 4'b0110,
               ALU_XOR  = 4'b0111,
               ALU_SLL  = 4'b1000,
               ALU_SRL  = 4'b1001,
               ALU_SRA  = 4'b1010,
               ALU_PASS = 4'b1111;

    wire is_rtype = (opcode == 7'b0110011);

    always @(*) begin
        regwrite    = 1'b0;
        memread     = 1'b0;
        memwrite    = 1'b0;
        branch      = 1'b0;
        jump        = 1'b0;
        jalr        = 1'b0;
        alusrc      = 1'b0;
        auipc       = 1'b0;
        alu_control = ALU_ADD;

        case (opcode)
            7'b0110011,
            7'b0010011: begin // R-type & I-type ALU
                regwrite = 1'b1;
                alusrc   = ~is_rtype;
                case (funct3)
                    3'b000:  alu_control = (is_rtype & funct7_b5) ? ALU_SUB : ALU_ADD;
                    3'b001:  alu_control = ALU_SLL;
                    3'b010:  alu_control = ALU_SLT;
                    3'b011:  alu_control = ALU_SLTU;
                    3'b100:  alu_control = ALU_XOR;
                    3'b101:  alu_control = funct7_b5 ? ALU_SRA : ALU_SRL;
                    3'b110:  alu_control = ALU_OR;
                    3'b111:  alu_control = ALU_AND;
                    default: alu_control = ALU_ADD;
                endcase
            end

            7'b0000011: begin // Load
                regwrite = 1'b1;
                alusrc   = 1'b1;
                memread  = 1'b1;
            end

            7'b0100011: begin // Store
                alusrc   = 1'b1;
                memwrite = 1'b1;
            end

            7'b1100011: begin // Branch
                branch      = 1'b1;
                alu_control = ALU_SUB;
            end

            7'b1101111,
            7'b1100111: begin // JAL & JALR
                regwrite = 1'b1;
                jump     = 1'b1;
                jalr     = ~opcode[3];
            end

            7'b0110111: begin // LUI
                regwrite    = 1'b1;
                alusrc      = 1'b1;
                alu_control = ALU_PASS;
            end

            7'b0010111: begin // AUIPC
                regwrite = 1'b1;
                alusrc   = 1'b1;
                auipc    = 1'b1;
            end

            default: ;
        endcase
    end

endmodule
