// ============================================================================
// DE2_TOP_RISC_V.v - Board Wrapper for Altera DE2 (Cyclone II EP2C35F672C6)
// ============================================================================
`timescale 1ns/1ps

module DE2_TOP_RISC_V (
    input         CLOCK_50,
    input  [3:0]  KEY,
    input  [17:0] SW,
    output [6:0]  HEX0,
    output [6:0]  HEX1,
    output [6:0]  HEX2,
    output [6:0]  HEX3,
    output [6:0]  HEX4,
    output [6:0]  HEX5,
    output [6:0]  HEX6,
    output [6:0]  HEX7,
    output [17:0] LEDR,
    output [8:0]  LEDG
);

    wire reset = ~KEY[1];

    // 50 MHz -> ~1.5 Hz divider for visual observation
    reg [24:0] clk_div;
    always @(posedge CLOCK_50 or posedge reset) begin
        if (reset)
            clk_div <= 25'd0;
        else
            clk_div <= clk_div + 25'd1;
    end

    // 2-FF synchronizer for manual step button KEY[0] (removes unused pulse FF)
    reg key0_s0, key0_s1;
    always @(posedge CLOCK_50 or posedge reset) begin
        if (reset) begin
            key0_s0 <= 1'b1;
            key0_s1 <= 1'b1;
        end
        else begin
            key0_s0 <= KEY[0];
            key0_s1 <= key0_s0;
        end
    end

    wire cpu_clock = SW[17] ? (SW[16] ? CLOCK_50 : clk_div[24]) : key0_s1;

    wire [31:0] cpu_pc, cpu_instruction, cpu_wb_data, cpu_reg_data;
    wire        cpu_stall, cpu_branch_taken, cpu_zero;

    PROCESSOR_PIPELINE cpu (
        .clock              (cpu_clock),
        .reset              (reset),
        .zero               (cpu_zero),
        .debug_reg_addr     (SW[4:0]),
        .debug_reg_data     (cpu_reg_data),
        .debug_pc           (cpu_pc),
        .debug_instruction  (cpu_instruction),
        .debug_stall        (cpu_stall),
        .debug_branch_taken (cpu_branch_taken),
        .debug_wb_data      (cpu_wb_data)
    );

    assign LEDG[0]   = cpu_zero;
    assign LEDG[1]   = cpu_stall;
    assign LEDG[2]   = cpu_branch_taken;
    assign LEDG[3]   = cpu_clock;
    assign LEDG[8:4] = 5'd0;

    assign LEDR[15:0] = cpu_wb_data[15:0];
    assign LEDR[16]   = (cpu_pc >= 32'h0000_0060);
    assign LEDR[17]   = (cpu_reg_data == 32'd100) & (SW[4:0] == 5'd18);

    SEG7_LUT seg_pc_high (.hex(cpu_pc[7:4]),         .seg(HEX7));
    SEG7_LUT seg_pc_low  (.hex(cpu_pc[3:0]),         .seg(HEX6));
    SEG7_LUT seg_rn_high (.hex({3'b000, SW[4]}),     .seg(HEX5));
    SEG7_LUT seg_rn_low  (.hex(SW[3:0]),             .seg(HEX4));
    SEG7_LUT seg_val_3   (.hex(cpu_reg_data[15:12]), .seg(HEX3));
    SEG7_LUT seg_val_2   (.hex(cpu_reg_data[11:8]),  .seg(HEX2));
    SEG7_LUT seg_val_1   (.hex(cpu_reg_data[7:4]),   .seg(HEX1));
    SEG7_LUT seg_val_0   (.hex(cpu_reg_data[3:0]),   .seg(HEX0));

endmodule


// ============================================================================
// SEG7_LUT - 4-bit Hex to Active-Low 7-Segment Decoder
// ============================================================================
module SEG7_LUT (
    input      [3:0] hex,
    output reg [6:0] seg
);
    always @(*) begin
        case (hex)
            4'h0:    seg = 7'b1000000;
            4'h1:    seg = 7'b1111001;
            4'h2:    seg = 7'b0100100;
            4'h3:    seg = 7'b0110000;
            4'h4:    seg = 7'b0011001;
            4'h5:    seg = 7'b0010010;
            4'h6:    seg = 7'b0000010;
            4'h7:    seg = 7'b1111000;
            4'h8:    seg = 7'b0000000;
            4'h9:    seg = 7'b0010000;
            4'hA:    seg = 7'b0001000;
            4'hB:    seg = 7'b0000011;
            4'hC:    seg = 7'b1000110;
            4'hD:    seg = 7'b0100001;
            4'hE:    seg = 7'b0000110;
            4'hF:    seg = 7'b0001110;
            default: seg = 7'b1111111;
        endcase
    end
endmodule
