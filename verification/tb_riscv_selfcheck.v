// ============================================================================
// tb_riscv_selfcheck.v - Runtime 8-Property Checker & Functional Coverage TB
// ============================================================================
`timescale 1ns/1ps

module tb_riscv_selfcheck;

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

    reg  [31:0] halt_pc;
    integer     max_cycles;
    reg  [1023:0] rtl_out_path;
    reg  [1023:0] chk_out_path;
    reg  [1023:0] cov_out_path;

    integer cyc;
    integer halt_stable;
    integer prev_stall;
    reg [31:0] prev_pc;

    // 8 Runtime Property Failure Counters (P1..P8)
    integer p1_fail, p2_fail, p3_fail, p4_fail, p5_fail, p6_fail, p7_fail, p8_fail;
    integer p1_checks, p2_checks, p3_checks, p4_checks, p5_checks, p6_checks, p7_checks, p8_checks;

    // Functional Coverage Counters
    reg [36:0] cov_rv32i; // 37 RV32I instructions bitmask
    integer cov_fwd_ex_ex, cov_fwd_wb_ex, cov_fwd_wb_mem, cov_fwd_wb_id;
    integer cov_stall_lu, cov_br_taken, cov_br_nottaken, cov_jal, cov_jalr;
    integer cov_mem_byte, cov_mem_half, cov_mem_word;

    integer fd, r;

    PROCESSOR_PIPELINE dut (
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

    initial begin
        clock = 1'b0;
        forever #5 clock = ~clock;
    end

    // Track instruction bitmask when valid non-flushed instruction enters ID/EX
    wire [6:0] id_op  = dut.datapath_module.id_instruction[6:0];
    wire [2:0] id_f3  = dut.datapath_module.id_instruction[14:12];
    wire       id_f7b = dut.datapath_module.id_instruction[30];
    wire       id_commit_en = !reset && !dut.datapath_module.flush_id_ex && (dut.datapath_module.id_pc < halt_pc);

    // Track WB->ID internal forwarding condition
    wire wb_id_bypass_a = dut.datapath_module.wb_regwrite &&
                          (|dut.datapath_module.wb_rd) &&
                          (dut.datapath_module.wb_rd == dut.datapath_module.id_rs1);
    wire wb_id_bypass_b = dut.datapath_module.wb_regwrite &&
                          (|dut.datapath_module.wb_rd) &&
                          (dut.datapath_module.wb_rd == dut.datapath_module.id_rs2);

    always @(posedge clock) begin
        // P8: No X/Z on critical control/state signals
        p8_checks <= p8_checks + 1;
        if ((^debug_pc === 1'bx) || (^debug_stall === 1'bx) || (^debug_branch_taken === 1'bx) ||
            (^dut.datapath_module.wb_regwrite === 1'bx) ||
            (^dut.datapath_module.mem_memwrite === 1'bx) ||
            (^dut.datapath_module.mem_memread === 1'bx)) begin
            p8_fail <= p8_fail + 1;
        end

        if (reset) begin
            // P3: Reset state integrity
            p3_checks <= p3_checks + 1;
            if ((debug_pc !== 32'd0) || dut.datapath_module.wb_regwrite ||
                dut.datapath_module.mem_memwrite || dut.datapath_module.mem_memread) begin
                p3_fail <= p3_fail + 1;
            end
            prev_stall <= 0;
            prev_pc    <= 32'd0;
        end
        else begin
            // P1: x0 hardwired zero on register file read ports
            p1_checks <= p1_checks + 1;
            if ((dut.datapath_module.id_rs1 == 5'd0 && dut.datapath_module.id_read_data1 !== 32'd0) ||
                (dut.datapath_module.id_rs2 == 5'd0 && dut.datapath_module.id_read_data2 !== 32'd0)) begin
                p1_fail <= p1_fail + 1;
            end

            // P2: PC 4-byte word aligned
            p2_checks <= p2_checks + 1;
            if (debug_pc[1:0] !== 2'b00) begin
                p2_fail <= p2_fail + 1;
            end

            // P4: Load-Use stall holds PC and inserts bubble in ID/EX
            if (prev_stall) begin
                p4_checks <= p4_checks + 1;
                if ((debug_pc !== prev_pc) ||
                    dut.datapath_module.ex_regwrite ||
                    dut.datapath_module.ex_memwrite ||
                    dut.datapath_module.ex_memread) begin
                    p4_fail <= p4_fail + 1;
                end
            end

            // P5: Branch flush priority overrides stall
            if (debug_branch_taken) begin
                p5_checks <= p5_checks + 1;
                if (dut.datapath_module.stall_pc || dut.datapath_module.stall_if_id ||
                    !dut.datapath_module.flush_if_id || !dut.datapath_module.flush_id_ex) begin
                    p5_fail <= p5_fail + 1;
                end
            end

            // P6: MemRead & MemWrite mutual exclusion
            p6_checks <= p6_checks + 1;
            if (dut.datapath_module.mem_memread && dut.datapath_module.mem_memwrite) begin
                p6_fail <= p6_fail + 1;
            end

            // P7: Forwarding legality (never 2'b11, never forward from x0)
            p7_checks <= p7_checks + 1;
            if ((dut.datapath_module.forward_a == 2'b11) || (dut.datapath_module.forward_b == 2'b11) ||
                ((dut.datapath_module.forward_a == 2'b10 || dut.datapath_module.forward_b == 2'b10) &&
                 (!dut.datapath_module.mem_regwrite || dut.datapath_module.mem_rd == 5'd0)) ||
                (dut.datapath_module.forward_mem_data &&
                 (!dut.datapath_module.wb_regwrite || dut.datapath_module.wb_rd == 5'd0))) begin
                p7_fail <= p7_fail + 1;
            end

            prev_stall <= debug_stall;
            prev_pc    <= debug_pc;

            // Coverage collection
            if (dut.datapath_module.forward_a == 2'b10 || dut.datapath_module.forward_b == 2'b10)
                cov_fwd_ex_ex <= cov_fwd_ex_ex + 1;
            if (dut.datapath_module.forward_a == 2'b01 || dut.datapath_module.forward_b == 2'b01)
                cov_fwd_wb_ex <= cov_fwd_wb_ex + 1;
            if (dut.datapath_module.forward_mem_data)
                cov_fwd_wb_mem <= cov_fwd_wb_mem + 1;
            if (wb_id_bypass_a || wb_id_bypass_b)
                cov_fwd_wb_id <= cov_fwd_wb_id + 1;
            if (debug_stall)
                cov_stall_lu <= cov_stall_lu + 1;

            if (dut.datapath_module.ex_branch && (dut.datapath_module.ex_pc < halt_pc)) begin
                if (dut.datapath_module.ex_pc_src)
                    cov_br_taken <= cov_br_taken + 1;
                else
                    cov_br_nottaken <= cov_br_nottaken + 1;
            end
            if (dut.datapath_module.ex_jump) begin
                if (dut.datapath_module.ex_jalr) cov_jalr <= cov_jalr + 1;
                else cov_jal <= cov_jal + 1;
            end
            if (dut.datapath_module.mem_memread || dut.datapath_module.mem_memwrite) begin
                case (dut.datapath_module.mem_funct3[1:0])
                    2'b00: cov_mem_byte <= cov_mem_byte + 1;
                    2'b01: cov_mem_half <= cov_mem_half + 1;
                    2'b10: cov_mem_word <= cov_mem_word + 1;
                    default: ;
                endcase
            end

            if (id_commit_en) begin
                case (id_op)
                    7'b0110111: cov_rv32i[0]  <= 1'b1; // LUI
                    7'b0010111: cov_rv32i[1]  <= 1'b1; // AUIPC
                    7'b1101111: cov_rv32i[2]  <= 1'b1; // JAL
                    7'b1100111: cov_rv32i[3]  <= 1'b1; // JALR
                    7'b1100011: begin
                        case (id_f3)
                            3'b000: cov_rv32i[4] <= 1'b1; // BEQ
                            3'b001: cov_rv32i[5] <= 1'b1; // BNE
                            3'b100: cov_rv32i[6] <= 1'b1; // BLT
                            3'b101: cov_rv32i[7] <= 1'b1; // BGE
                            3'b110: cov_rv32i[8] <= 1'b1; // BLTU
                            3'b111: cov_rv32i[9] <= 1'b1; // BGEU
                            default: ;
                        endcase
                    end
                    7'b0000011: begin
                        case (id_f3)
                            3'b000: cov_rv32i[10] <= 1'b1; // LB
                            3'b001: cov_rv32i[11] <= 1'b1; // LH
                            3'b010: cov_rv32i[12] <= 1'b1; // LW
                            3'b100: cov_rv32i[13] <= 1'b1; // LBU
                            3'b101: cov_rv32i[14] <= 1'b1; // LHU
                            default: ;
                        endcase
                    end
                    7'b0100011: begin
                        case (id_f3)
                            3'b000: cov_rv32i[15] <= 1'b1; // SB
                            3'b001: cov_rv32i[16] <= 1'b1; // SH
                            3'b010: cov_rv32i[17] <= 1'b1; // SW
                            default: ;
                        endcase
                    end
                    7'b0010011: begin
                        case (id_f3)
                            3'b000: cov_rv32i[18] <= 1'b1; // ADDI
                            3'b010: cov_rv32i[19] <= 1'b1; // SLTI
                            3'b011: cov_rv32i[20] <= 1'b1; // SLTIU
                            3'b100: cov_rv32i[21] <= 1'b1; // XORI
                            3'b110: cov_rv32i[22] <= 1'b1; // ORI
                            3'b111: cov_rv32i[23] <= 1'b1; // ANDI
                            3'b001: cov_rv32i[24] <= 1'b1; // SLLI
                            3'b101: begin
                                if (id_f7b) cov_rv32i[26] <= 1'b1; // SRAI
                                else        cov_rv32i[25] <= 1'b1; // SRLI
                            end
                            default: ;
                        endcase
                    end
                    7'b0110011: begin
                        case (id_f3)
                            3'b000: begin
                                if (id_f7b) cov_rv32i[28] <= 1'b1; // SUB
                                else        cov_rv32i[27] <= 1'b1; // ADD
                            end
                            3'b001: cov_rv32i[29] <= 1'b1; // SLL
                            3'b010: cov_rv32i[30] <= 1'b1; // SLT
                            3'b011: cov_rv32i[31] <= 1'b1; // SLTU
                            3'b100: cov_rv32i[32] <= 1'b1; // XOR
                            3'b101: begin
                                if (id_f7b) cov_rv32i[34] <= 1'b1; // SRA
                                else        cov_rv32i[33] <= 1'b1; // SRL
                            end
                            3'b110: cov_rv32i[35] <= 1'b1; // OR
                            3'b111: cov_rv32i[36] <= 1'b1; // AND
                            default: ;
                        endcase
                    end
                    default: ;
                endcase
            end
        end
    end

    initial begin
        halt_pc    = 32'h00000100;
        max_cycles = 2500;
        rtl_out_path = "rtl_out.txt";
        chk_out_path = "checker.log";
        cov_out_path = "coverage.log";

        if ($value$plusargs("HALT_PC=%h", halt_pc)) ;
        if ($value$plusargs("MAX_CYCLES=%d", max_cycles)) ;
        if ($value$plusargs("RTL_OUT=%s", rtl_out_path)) ;
        if ($value$plusargs("CHK_OUT=%s", chk_out_path)) ;
        if ($value$plusargs("COV_OUT=%s", cov_out_path)) ;

        p1_fail = 0; p2_fail = 0; p3_fail = 0; p4_fail = 0;
        p5_fail = 0; p6_fail = 0; p7_fail = 0; p8_fail = 0;
        p1_checks = 0; p2_checks = 0; p3_checks = 0; p4_checks = 0;
        p5_checks = 0; p6_checks = 0; p7_checks = 0; p8_checks = 0;

        cov_rv32i = 37'd0;
        cov_fwd_ex_ex = 0; cov_fwd_wb_ex = 0; cov_fwd_wb_mem = 0; cov_fwd_wb_id = 0;
        cov_stall_lu = 0; cov_br_taken = 0; cov_br_nottaken = 0; cov_jal = 0; cov_jalr = 0;
        cov_mem_byte = 0; cov_mem_half = 0; cov_mem_word = 0;

        debug_reg_addr = 5'd0;
        reset = 1'b1;
        halt_stable = 0;

        #25;
        @(negedge clock);
        reset = 1'b0;

        for (cyc = 0; cyc < max_cycles; cyc = cyc + 1) begin
            @(posedge clock);
            #1;
            if (debug_pc >= halt_pc) begin
                halt_stable = halt_stable + 1;
                if (halt_stable >= 12) begin
                    cyc = max_cycles;
                end
            end
            else begin
                halt_stable = 0;
            end
        end

        // Final debug bus check on x0
        debug_reg_addr = 5'd0;
        #1;
        p1_checks = p1_checks + 1;
        if (debug_reg_data !== 32'd0) p1_fail = p1_fail + 1;

        // Dump RTL state
        fd = $fopen(rtl_out_path, "w");
        $fwrite(fd, "FINAL_PC=%08x\n", debug_pc);
        $fwrite(fd, "HALT_STABLE=%0d\n", halt_stable);
        for (r = 0; r < 32; r = r + 1) begin
            debug_reg_addr = r[4:0];
            #1;
            $fwrite(fd, "X%02d=%08x\n", r, debug_reg_data);
        end
        for (r = 0; r < 64; r = r + 1) begin
            $fwrite(fd, "MEM%02d=%08x\n", r, dut.datapath_module.data_memory.ram[r]);
        end
        $fclose(fd);

        // Dump Checker Results
        fd = $fopen(chk_out_path, "w");
        $fwrite(fd, "P1_x0_zero %0d %0d\n", p1_checks, p1_fail);
        $fwrite(fd, "P2_pc_align %0d %0d\n", p2_checks, p2_fail);
        $fwrite(fd, "P3_reset %0d %0d\n", p3_checks, p3_fail);
        $fwrite(fd, "P4_load_use_stall %0d %0d\n", p4_checks, p4_fail);
        $fwrite(fd, "P5_branch_flush %0d %0d\n", p5_checks, p5_fail);
        $fwrite(fd, "P6_mem_mutex %0d %0d\n", p6_checks, p6_fail);
        $fwrite(fd, "P7_fwd_legality %0d %0d\n", p7_checks, p7_fail);
        $fwrite(fd, "P8_no_x_state %0d %0d\n", p8_checks, p8_fail);
        $fclose(fd);

        // Dump Coverage Results
        fd = $fopen(cov_out_path, "w");
        $fwrite(fd, "RV32I_MASK=%010x\n", cov_rv32i);
        $fwrite(fd, "FWD_EX_EX=%0d\n", cov_fwd_ex_ex);
        $fwrite(fd, "FWD_WB_EX=%0d\n", cov_fwd_wb_ex);
        $fwrite(fd, "FWD_WB_MEM=%0d\n", cov_fwd_wb_mem);
        $fwrite(fd, "FWD_WB_ID=%0d\n", cov_fwd_wb_id);
        $fwrite(fd, "STALL_LOAD_USE=%0d\n", cov_stall_lu);
        $fwrite(fd, "BR_TAKEN=%0d\n", cov_br_taken);
        $fwrite(fd, "BR_NOTTAKEN=%0d\n", cov_br_nottaken);
        $fwrite(fd, "JAL=%0d\n", cov_jal);
        $fwrite(fd, "JALR=%0d\n", cov_jalr);
        $fwrite(fd, "MEM_BYTE=%0d\n", cov_mem_byte);
        $fwrite(fd, "MEM_HALF=%0d\n", cov_mem_half);
        $fwrite(fd, "MEM_WORD=%0d\n", cov_mem_word);
        $fclose(fd);

        $display("SELFCHECK_DONE P_FAIL_SUM=%0d", p1_fail+p2_fail+p3_fail+p4_fail+p5_fail+p6_fail+p7_fail+p8_fail);
        $finish;
    end

endmodule
