// ============================================================================
// ALU.v - Shared-Resource 32-bit ALU (Single Adder/Subtractor & Right Shifter)
// ============================================================================
`timescale 1ns/1ps

module ALU (
    input      [31:0] in1,
    input      [31:0] in2,
    input      [3:0]  alu_control,
    output reg [31:0] alu_result,
    output            zero_flag,
    output            lt_signed,
    output            lt_unsigned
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

    wire        is_sub    = (alu_control == ALU_SUB) |
                            (alu_control == ALU_SLT) |
                            (alu_control == ALU_SLTU);
    wire [31:0] b_mux     = is_sub ? ~in2 : in2;
    wire [32:0] add_full  = {1'b0, in1} + {1'b0, b_mux} + {32'd0, is_sub};
    wire [31:0] adder_sum = add_full[31:0];
    wire        carry_out = add_full[32];

    assign lt_unsigned = ~carry_out;
    assign lt_signed   = (in1[31] != in2[31]) ? in1[31] : adder_sum[31];

    wire signed [32:0] shr_in  = {(alu_control == ALU_SRA) & in1[31], in1};
    wire        [32:0] shr_out = shr_in >>> in2[4:0];

    always @(*) begin
        case (alu_control)
            ALU_AND:  alu_result = in1 & in2;
            ALU_OR:   alu_result = in1 | in2;
            ALU_ADD,
            ALU_SUB:  alu_result = adder_sum;
            ALU_SLT:  alu_result = {31'd0, lt_signed};
            ALU_SLTU: alu_result = {31'd0, lt_unsigned};
            ALU_XOR:  alu_result = in1 ^ in2;
            ALU_SLL:  alu_result = in1 << in2[4:0];
            ALU_SRL,
            ALU_SRA:  alu_result = shr_out[31:0];
            ALU_PASS: alu_result = in2;
            default:  alu_result = 32'd0;
        endcase
    end

    assign zero_flag = ~(|alu_result);

endmodule
