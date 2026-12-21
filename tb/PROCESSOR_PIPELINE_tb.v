// ============================================================================
// PROCESSOR_PIPELINE_tb.v - Self-Checking Testbench & Waveform Generator
// Verifies: ALU ops, Forwarding (EX->EX, WB->EX, WB->ID), Load-Use Stall,
//           Word/Halfword Load & Store, Branch Loop (Fibonacci), and Debug Bus
// ============================================================================
`timescale 1ns/1ps

module PROCESSOR_PIPELINE_tb;

    reg         clock;
    reg         reset;
    reg  [4:0]  debug_reg_addr;
    wire        zero;
    wire [31:0] debug_reg_data;
    wire [31:0] debug_pc;
    wire [31:0] debug_instruction;
    wire        debug_stall;
    wire        debug_branch_taken;
    wire [31:0] debug_wb_data;

    integer cycle_cnt;
    integer err_cnt;
    integer r;

    PROCESSOR_PIPELINE uut (
        .clock              (clock),
        .reset              (reset),
        .zero               (zero),
        .debug_reg_addr     (debug_reg_addr),
        .debug_reg_data     (debug_reg_data),
        .debug_pc           (debug_pc),
        .debug_instruction  (debug_instruction),
        .debug_stall        (debug_stall),
        .debug_branch_taken (debug_branch_taken),
        .debug_wb_data      (debug_wb_data)
    );

    // 100 MHz System Clock (T = 10 ns)
    initial begin
        clock = 1'b0;
        forever #5 clock = ~clock;
    end

    // VCD Waveform Dump for GTKWave / Surfer / EDA Viewers
    initial begin
        $dumpfile("processor_pipeline_wave.vcd");
        $dumpvars(0, PROCESSOR_PIPELINE_tb);
    end

    // Cycle-by-cycle Pipeline Trace Monitor
    always @(posedge clock) begin
        if (reset) begin
            cycle_cnt <= 0;
        end
        else begin
            cycle_cnt <= cycle_cnt + 1;
            if (cycle_cnt <= 58) begin
                $display("Cyc %2d | t=%4dns | PC=0x%02h | Instr=0x%08h | Stall=%b | BrTaken=%b | FwdA=%b FwdB=%b | ALU=0x%08h | WB(x%02d<=0x%08h)",
                         cycle_cnt, $time,
                         debug_pc[7:0], debug_instruction,
                         debug_stall, debug_branch_taken,
                         uut.datapath_module.forward_a,
                         uut.datapath_module.forward_b,
                         uut.datapath_module.ex_alu_result,
                         uut.datapath_module.wb_regwrite ? uut.datapath_module.wb_rd : 5'd0,
                         debug_wb_data);
            end
        end
    end

    // Task for automated register assertion
    task check_reg(input [4:0] reg_idx, input [31:0] expected, input [127:0] label);
        reg [31:0] actual;
        begin
            debug_reg_addr = reg_idx;
            #2;
            actual = debug_reg_data;
            if (actual !== expected) begin
                $display("[FAIL] x%-2d (%0s): Actual = 0x%08h (%0d), Expected = 0x%08h (%0d)",
                         reg_idx, label, actual, $signed(actual), expected, $signed(expected));
                err_cnt = err_cnt + 1;
            end
            else begin
                $display("[PASS] x%-2d (%0s) = %0d (0x%08h)",
                         reg_idx, label, $signed(actual), actual);
            end
            #8; // Hold 1 clock period so register readout is clearly visible on waveform
        end
    endtask

    initial begin
        err_cnt        = 0;
        debug_reg_addr = 5'd0;
        reset          = 1'b1;

        $display("\n==========================================================================================================");
        $display("                 STARTING 5-STAGE PIPELINED RISC-V RV32I WAVEFORM & SELF-CHECK SIMULATION                 ");
        $display("==========================================================================================================");

        #25;
        @(negedge clock);
        reset = 1'b0;

        // Run 60 clock cycles (600 ns) for full program + Fibonacci loop completion
        repeat (60) @(posedge clock);

        $display("\n==========================================================================================================");
        $display("                       SWEEPING & VERIFYING ARCHITECTURAL REGISTERS ON WAVEFORM BUS                       ");
        $display("==========================================================================================================");

        // Sweep registers on debug_reg_addr/debug_reg_data (visible directly on waveform!)
        check_reg(5'd0,  32'd0,     "zero     ");
        check_reg(5'd1,  32'd5,     "ADDI     ");
        check_reg(5'd2,  32'd3,     "ADDI     ");
        check_reg(5'd3,  32'd8,     "ADD+Fwd  ");
        check_reg(5'd4,  32'd2,     "SUB+Fwd  ");
        check_reg(5'd5,  32'd1,     "AND      ");
        check_reg(5'd6,  32'd7,     "OR       ");
        check_reg(5'd7,  32'd6,     "XOR      ");
        check_reg(5'd8,  32'd40,    "SLL      ");
        check_reg(5'd9,  32'd1,     "SLT      ");
        check_reg(5'd10, 32'd8,     "LW Mem[0]");
        check_reg(5'd11, 32'd13,    "LU-Stall ");
        check_reg(5'd12, 32'h00123, "ADDI Hex ");
        check_reg(5'd13, 32'h00123, "SH+LHU   ");
        check_reg(5'd14, 32'd5,     "Fib a    ");
        check_reg(5'd15, 32'd8,     "Fib b    ");
        check_reg(5'd16, 32'd0,     "Loop Cnt ");
        check_reg(5'd17, 32'd8,     "Fib(6)   ");
        check_reg(5'd18, 32'd100,   "Done Flag");

        // Verify Data Memory contents
        if (uut.datapath_module.data_memory.ram[0] !== 32'd8 ||
            uut.datapath_module.data_memory.ram[1] !== 32'h0000_0123) begin
            $display("[FAIL] DATA_MEM mismatch: ram[0]=0x%08h, ram[1]=0x%08h",
                     uut.datapath_module.data_memory.ram[0],
                     uut.datapath_module.data_memory.ram[1]);
            err_cnt = err_cnt + 1;
        end
        else begin
            $display("[PASS] DATA_MEM verified: Mem[0x00] = 8 (SW), Mem[0x04] = 0x00000123 (SH)");
        end

        $display("==========================================================================================================");
        if (err_cnt == 0)
            $display(">>> [PASSED] ALL 20 ARCHITECTURAL REGISTER & MEMORY ASSERTIONS PASSED WITH 0 ERRORS! <<<\n");
        else
            $display(">>> [FAILED] TOTAL ERRORS DETECTED: %0d <<<\n", err_cnt);

        #20;
        $finish;
    end

endmodule
