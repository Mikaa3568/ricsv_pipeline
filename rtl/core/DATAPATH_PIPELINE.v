// ============================================================================
// DATAPATH_PIPELINE.v - PPA-Optimized 5-Stage Pipelined Datapath (RV32I)
// ============================================================================
`timescale 1ns/1ps

module DATAPATH_PIPELINE (
    input         clock,
    input         reset,
    input  [31:0] if_instruction,
    input  [31:0] if_pc,
    output        stall_pc,
    output        ex_pc_src,
    output [31:0] ex_pc_target,
    output [31:0] wb_write_data,
    output        zero_flag,
    input  [4:0]  debug_reg_num,
    output [31:0] debug_reg_data
);

    // IF/ID & ID Stage Signals
    wire [31:0] id_instruction, id_pc, id_imm, id_read_data1, id_read_data2;
    wire        stall_if_id, flush_if_id, flush_id_ex;
    wire        id_regwrite, id_memread, id_memwrite, id_branch, id_jump, id_jalr, id_alusrc, id_auipc;
    wire [3:0]  id_alu_control;

    wire [6:0]  id_opcode    = id_instruction[6:0];
    wire [4:0]  id_rd        = id_instruction[11:7];
    wire [2:0]  id_funct3    = id_instruction[14:12];
    wire [4:0]  id_rs1       = id_instruction[19:15];
    wire [4:0]  id_rs2       = id_instruction[24:20];
    wire        id_funct7_b5 = id_instruction[30];

    // ID/EX & EX Stage Signals
    wire        ex_regwrite, ex_memread, ex_memwrite, ex_branch, ex_jump, ex_jalr, ex_alusrc, ex_auipc;
    wire [3:0]  ex_alu_control;
    wire [31:0] ex_pc, ex_read_data1, ex_read_data2, ex_imm, ex_alu_result;
    wire [2:0]  ex_funct3;
    wire [4:0]  ex_rs1, ex_rs2, ex_rd;
    wire [1:0]  forward_a, forward_b;
    wire        forward_mem_data, ex_lt_signed, ex_lt_unsigned;

    // EX/MEM & MEM Stage Signals
    wire        mem_regwrite, mem_memread, mem_memwrite;
    wire [31:0] mem_alu_result, mem_write_data, mem_read_data;
    wire [4:0]  mem_rs2, mem_rd;
    wire [2:0]  mem_funct3;

    // MEM/WB & WB Stage Signals
    wire        wb_regwrite, wb_memtoreg;
    wire [31:0] wb_alu_result, wb_read_data;
    wire [4:0]  wb_rd;

    // 1. IF/ID Pipeline Register
    IF_ID_REG if_id_reg (
        .clock          (clock),
        .reset          (reset),
        .stall          (stall_if_id),
        .flush          (flush_if_id),
        .if_pc          (if_pc),
        .if_instruction (if_instruction),
        .id_pc          (id_pc),
        .id_instruction (id_instruction)
    );

    // 2. ID Stage: Immediate, Control, Register File, Hazard Unit
    IMM_GEN imm_generator (
        .instruction (id_instruction),
        .imm_ext     (id_imm)
    );

    CONTROL control_unit (
        .opcode      (id_opcode),
        .funct3      (id_funct3),
        .funct7_b5   (id_funct7_b5),
        .regwrite    (id_regwrite),
        .memread     (id_memread),
        .memwrite    (id_memwrite),
        .branch      (id_branch),
        .jump        (id_jump),
        .jalr        (id_jalr),
        .alusrc      (id_alusrc),
        .auipc       (id_auipc),
        .alu_control (id_alu_control)
    );

    REG_FILE reg_file (
        .clock          (clock),
        .reset          (reset),
        .regwrite       (wb_regwrite),
        .read_reg_num1  (id_rs1),
        .read_reg_num2  (id_rs2),
        .write_reg      (wb_rd),
        .write_data     (wb_write_data),
        .read_data1     (id_read_data1),
        .read_data2     (id_read_data2),
        .debug_reg_num  (debug_reg_num),
        .debug_reg_data (debug_reg_data)
    );

    HAZARD_DETECTION hazard_unit (
        .id_ex_rd        (ex_rd),
        .id_ex_memread   (ex_memread),
        .if_id_rs1       (id_rs1),
        .if_id_rs2       (id_rs2),
        .if_id_opcode    (id_opcode),
        .branch_taken_ex (ex_pc_src),
        .stall_pc        (stall_pc),
        .stall_if_id     (stall_if_id),
        .flush_if_id     (flush_if_id),
        .flush_id_ex     (flush_id_ex)
    );

    // 3. ID/EX Pipeline Register
    ID_EX_REG id_ex_reg (
        .clock          (clock),
        .reset          (reset),
        .flush          (flush_id_ex),
        .id_regwrite    (id_regwrite),
        .id_memread     (id_memread),
        .id_memwrite    (id_memwrite),
        .id_branch      (id_branch),
        .id_jump        (id_jump),
        .id_jalr        (id_jalr),
        .id_alusrc      (id_alusrc),
        .id_auipc       (id_auipc),
        .id_alu_control (id_alu_control),
        .id_pc          (id_pc),
        .id_read_data1  (id_read_data1),
        .id_read_data2  (id_read_data2),
        .id_imm         (id_imm),
        .id_funct3      (id_funct3),
        .id_rs1         (id_rs1),
        .id_rs2         (id_rs2),
        .id_rd          (id_rd),
        .ex_regwrite    (ex_regwrite),
        .ex_memread     (ex_memread),
        .ex_memwrite    (ex_memwrite),
        .ex_branch      (ex_branch),
        .ex_jump        (ex_jump),
        .ex_jalr        (ex_jalr),
        .ex_alusrc      (ex_alusrc),
        .ex_auipc       (ex_auipc),
        .ex_alu_control (ex_alu_control),
        .ex_pc          (ex_pc),
        .ex_read_data1  (ex_read_data1),
        .ex_read_data2  (ex_read_data2),
        .ex_imm         (ex_imm),
        .ex_funct3      (ex_funct3),
        .ex_rs1         (ex_rs1),
        .ex_rs2         (ex_rs2),
        .ex_rd          (ex_rd)
    );

    // 4. EX Stage: Forwarding, Shared ALU, Fast Branch & Pre-Muxed Target Adder
    FORWARDING_UNIT forwarding_unit (
        .id_ex_rs1        (ex_rs1),
        .id_ex_rs2        (ex_rs2),
        .ex_mem_rs2       (mem_rs2),
        .ex_mem_rd        (mem_rd),
        .ex_mem_regwrite  (mem_regwrite),
        .mem_wb_rd        (wb_rd),
        .mem_wb_regwrite  (wb_regwrite),
        .forward_a        (forward_a),
        .forward_b        (forward_b),
        .forward_mem_data (forward_mem_data)
    );

    wire [31:0] ex_fwd_a   = (forward_a == 2'b10) ? mem_alu_result :
                             (forward_a == 2'b01) ? wb_write_data  : ex_read_data1;
    wire [31:0] ex_fwd_b   = (forward_b == 2'b10) ? mem_alu_result :
                             (forward_b == 2'b01) ? wb_write_data  : ex_read_data2;
    wire [31:0] ex_alu_in1 = ex_auipc  ? ex_pc  : ex_fwd_a;
    wire [31:0] ex_alu_in2 = ex_alusrc ? ex_imm : ex_fwd_b;

    ALU alu_inst (
        .in1         (ex_alu_in1),
        .in2         (ex_alu_in2),
        .alu_control (ex_alu_control),
        .alu_result  (ex_alu_result),
        .zero_flag   (zero_flag),
        .lt_signed   (ex_lt_signed),
        .lt_unsigned (ex_lt_unsigned)
    );

    wire eq_fwd = ~(|(ex_fwd_a ^ ex_fwd_b));
    reg  branch_cond;
    always @(*) begin
        case (ex_funct3)
            3'b000:  branch_cond =  eq_fwd;
            3'b001:  branch_cond = ~eq_fwd;
            3'b100:  branch_cond =  ex_lt_signed;
            3'b101:  branch_cond = ~ex_lt_signed;
            3'b110:  branch_cond =  ex_lt_unsigned;
            3'b111:  branch_cond = ~ex_lt_unsigned;
            default: branch_cond =  1'b0;
        endcase
    end

    assign ex_pc_src = (ex_branch & branch_cond) | ex_jump;

    wire [31:0] target_base  = ex_jalr ? ex_fwd_a : ex_pc;
    wire [31:0] target_sum   = target_base + ex_imm;
    assign ex_pc_target      = {target_sum[31:1], target_sum[0] & ~ex_jalr};

    wire [31:0] ex_pc_plus_4 = {ex_pc[31:2] + 30'd1, ex_pc[1:0]};
    wire [31:0] ex_exec_out  = ex_jump ? ex_pc_plus_4 : ex_alu_result;

    // 5. EX/MEM Pipeline Register
    EX_MEM_REG ex_mem_reg (
        .clock          (clock),
        .reset          (reset),
        .ex_regwrite    (ex_regwrite),
        .ex_memread     (ex_memread),
        .ex_memwrite    (ex_memwrite),
        .ex_alu_result  (ex_exec_out),
        .ex_write_data  (ex_fwd_b),
        .ex_rs2         (ex_rs2),
        .ex_rd          (ex_rd),
        .ex_funct3      (ex_funct3),
        .mem_regwrite   (mem_regwrite),
        .mem_memread    (mem_memread),
        .mem_memwrite   (mem_memwrite),
        .mem_alu_result (mem_alu_result),
        .mem_write_data (mem_write_data),
        .mem_rs2        (mem_rs2),
        .mem_rd         (mem_rd),
        .mem_funct3     (mem_funct3)
    );

    // 6. MEM Stage
    wire [31:0] mem_store_data = forward_mem_data ? wb_write_data : mem_write_data;

    DATA_MEM data_memory (
        .clock      (clock),
        .reset      (reset),
        .mem_read   (mem_memread),
        .mem_write  (mem_memwrite),
        .funct3     (mem_funct3),
        .address    (mem_alu_result),
        .write_data (mem_store_data),
        .read_data  (mem_read_data)
    );

    // 7. MEM/WB Pipeline Register
    MEM_WB_REG mem_wb_reg (
        .clock          (clock),
        .reset          (reset),
        .mem_regwrite   (mem_regwrite),
        .mem_memtoreg   (mem_memread),
        .mem_alu_result (mem_alu_result),
        .mem_read_data  (mem_read_data),
        .mem_rd         (mem_rd),
        .wb_regwrite    (wb_regwrite),
        .wb_memtoreg    (wb_memtoreg),
        .wb_alu_result  (wb_alu_result),
        .wb_read_data   (wb_read_data),
        .wb_rd          (wb_rd)
    );

    // 8. WB Stage: 2:1 Write-Back MUX
    assign wb_write_data = wb_memtoreg ? wb_read_data : wb_alu_result;

endmodule
