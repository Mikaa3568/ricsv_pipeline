// ============================================================================
// riscv_sva.sv - 6 SystemVerilog Assertions bound to PROCESSOR_PIPELINE (Verilator SVA)
// ============================================================================
module riscv_sva (
    input logic        clock,
    input logic        reset,
    input logic [31:0] if_pc,
    input logic        stall_pc,
    input logic        stall_if_id,
    input logic        flush_if_id,
    input logic        flush_id_ex,
    input logic        ex_pc_src,
    input logic        mem_memread,
    input logic        mem_memwrite,
    input logic [1:0]  forward_a,
    input logic [1:0]  forward_b,
    input logic [4:0]  wb_rd,
    input logic [31:0] wb_write_data
);

    logic        past_valid;
    logic [31:0] prev_pc;
    logic        prev_stall;

    always_ff @(posedge clock or posedge reset) begin
        if (reset) begin
            past_valid <= 1'b0;
            prev_pc    <= 32'd0;
            prev_stall <= 1'b0;
        end else begin
            past_valid <= 1'b1;
            prev_pc    <= if_pc;
            prev_stall <= stall_pc;
        end
    end

    // A1: PC always 4-byte aligned
    always_comb begin
        A1_pc_word_aligned: assert (if_pc[1:0] == 2'b00);
    end

    // A2: Data memory read and write are mutually exclusive
    always_comb begin
        A2_mem_rw_mutex: assert (!(mem_memread && mem_memwrite));
    end

    // A3: Forwarding MUX selectors never take reserved encoding 2'b11
    always_comb begin
        A3_fwd_sel_legal: assert ((forward_a != 2'b11) && (forward_b != 2'b11));
    end

    // A4: Taken branch/jump flush always overrides stall
    always_comb begin
        A4_branch_overrides_stall: assert (!ex_pc_src || (!stall_pc && !stall_if_id && flush_if_id && flush_id_ex));
    end

    // A5: Stall freezes PC across consecutive rising clock edges
    always_ff @(posedge clock) begin
        if (!reset && past_valid && prev_stall) begin
            A5_stall_freezes_pc: assert (if_pc == prev_pc);
        end
    end

    // A6: While reset is asserted, PC remains at 0 and memory writes are inhibited
    always_ff @(posedge clock) begin
        if (reset) begin
            A6_reset_safe_state: assert ((if_pc == 32'd0) && !mem_memwrite);
        end
    end

endmodule

bind PROCESSOR_PIPELINE riscv_sva u_riscv_sva (
    .clock         (clock),
    .reset         (reset),
    .if_pc         (if_pc),
    .stall_pc      (stall_pc),
    .stall_if_id   (datapath_module.stall_if_id),
    .flush_if_id   (datapath_module.flush_if_id),
    .flush_id_ex   (datapath_module.flush_id_ex),
    .ex_pc_src     (ex_pc_src),
    .mem_memread   (datapath_module.mem_memread),
    .mem_memwrite  (datapath_module.mem_memwrite),
    .forward_a     (datapath_module.forward_a),
    .forward_b     (datapath_module.forward_b),
    .wb_rd         (datapath_module.wb_rd),
    .wb_write_data (wb_write_data)
);
