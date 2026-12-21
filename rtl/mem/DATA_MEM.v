// ============================================================================
// DATA_MEM.v - 256-Byte Data Memory with Hierarchical Sub-Word MUX Sharing
// ============================================================================
`timescale 1ns/1ps

module DATA_MEM (
    input             clock,
    input             reset,
    input             mem_read,
    input             mem_write,
    input      [2:0]  funct3,
    input      [31:0] address,
    input      [31:0] write_data,
    output reg [31:0] read_data
);

    reg [31:0] ram [0:63];
    integer i;

    wire        addr_valid  = ~(|address[31:8]);
    wire [5:0]  word_addr   = address[7:2];
    wire [1:0]  byte_offset = address[1:0];
    wire [31:0] raw_word    = addr_valid ? ram[word_addr] : 32'd0;

    wire [15:0] sel_half    = byte_offset[1] ? raw_word[31:16] : raw_word[15:0];
    wire [7:0]  sel_byte    = byte_offset[0] ? sel_half[15:8]  : sel_half[7:0];
    wire        sign_ext_en = ~funct3[2];

    initial begin
        for (i = 0; i < 64; i = i + 1)
            ram[i] = 32'd0;
    end

    always @(posedge clock) begin
        if (mem_write && addr_valid) begin
            case (funct3)
                3'b000: begin // SB
                    case (byte_offset)
                        2'b00: ram[word_addr][7:0]   <= write_data[7:0];
                        2'b01: ram[word_addr][15:8]  <= write_data[7:0];
                        2'b10: ram[word_addr][23:16] <= write_data[7:0];
                        2'b11: ram[word_addr][31:24] <= write_data[7:0];
                    endcase
                end
                3'b001: begin // SH
                    if (byte_offset[1])
                        ram[word_addr][31:16] <= write_data[15:0];
                    else
                        ram[word_addr][15:0]  <= write_data[15:0];
                end
                default: ram[word_addr] <= write_data; // SW
            endcase
        end
    end

    always @(*) begin
        if (!mem_read) begin
            read_data = 32'd0;
        end
        else begin
            case (funct3)
                3'b000,
                3'b100:  read_data = {{24{sign_ext_en & sel_byte[7]}},  sel_byte}; // LB / LBU
                3'b001,
                3'b101:  read_data = {{16{sign_ext_en & sel_half[15]}}, sel_half}; // LH / LHU
                default: read_data = raw_word;                                     // LW
            endcase
        end
    end

endmodule
