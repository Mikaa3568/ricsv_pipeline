"""Stimulus generator for Self-Checking RV32I Pipeline Verification.

Generates:
- 18 directed test programs (T01..T18) covering all 37 RV32I instructions,
  x0 immutability, all 4 forwarding paths, Load-Use stall, non-consumer zero-stall,
  byte/half/word memory ops, all 6 branches, JAL/JALR, and Fibonacci stress loop.
- 3 random test suites (seeds 42, 1337, 2026), each with 500 RV32I instructions
  (1,500 random instructions total).
"""

from __future__ import annotations

import json
import random
from pathlib import Path

VERIF_DIR = Path(__file__).resolve().parent
STIM_DIR = VERIF_DIR / "stim"
STIM_DIR.mkdir(parents=True, exist_ok=True)

NOP = 0x00000013
HALT = 0x00000063  # beq x0, x0, 0


# RV32I instruction encoders
def enc_r(funct7: int, rs2: int, rs1: int, funct3: int, rd: int, opcode: int = 0x33) -> int:
    return ((funct7 & 0x7F) << 25) | ((rs2 & 0x1F) << 20) | ((rs1 & 0x1F) << 15) | ((funct3 & 0x7) << 12) | ((rd & 0x1F) << 7) | (opcode & 0x7F)


def enc_i(imm: int, rs1: int, funct3: int, rd: int, opcode: int = 0x13) -> int:
    return ((imm & 0xFFF) << 20) | ((rs1 & 0x1F) << 15) | ((funct3 & 0x7) << 12) | ((rd & 0x1F) << 7) | (opcode & 0x7F)


def enc_s(imm: int, rs2: int, rs1: int, funct3: int) -> int:
    u = imm & 0xFFF
    return (((u >> 5) & 0x7F) << 25) | ((rs2 & 0x1F) << 20) | ((rs1 & 0x1F) << 15) | ((funct3 & 0x7) << 12) | ((u & 0x1F) << 7) | 0x23


def enc_b(imm: int, rs2: int, rs1: int, funct3: int) -> int:
    u = imm & 0x1FFF
    b12 = (u >> 12) & 0x1
    b11 = (u >> 11) & 0x1
    b10_5 = (u >> 5) & 0x3F
    b4_1 = (u >> 1) & 0xF
    return (b12 << 31) | (b10_5 << 25) | ((rs2 & 0x1F) << 20) | ((rs1 & 0x1F) << 15) | ((funct3 & 0x7) << 12) | (b4_1 << 8) | (b11 << 7) | 0x63


def enc_u(imm20: int, rd: int, opcode: int) -> int:
    return ((imm20 & 0xFFFFF) << 12) | ((rd & 0x1F) << 7) | (opcode & 0x7F)


def enc_j(imm: int, rd: int) -> int:
    u = imm & 0x1FFFFF
    b20 = (u >> 20) & 0x1
    b19_12 = (u >> 12) & 0xFF
    b11 = (u >> 11) & 0x1
    b10_1 = (u >> 1) & 0x3FF
    return (b20 << 31) | (b10_1 << 21) | (b11 << 20) | (b19_12 << 12) | ((rd & 0x1F) << 7) | 0x6F


# Convenience aliases
ADD = lambda rd, rs1, rs2: enc_r(0x00, rs2, rs1, 0, rd)
SUB = lambda rd, rs1, rs2: enc_r(0x20, rs2, rs1, 0, rd)
SLL = lambda rd, rs1, rs2: enc_r(0x00, rs2, rs1, 1, rd)
SLT = lambda rd, rs1, rs2: enc_r(0x00, rs2, rs1, 2, rd)
SLTU = lambda rd, rs1, rs2: enc_r(0x00, rs2, rs1, 3, rd)
XOR = lambda rd, rs1, rs2: enc_r(0x00, rs2, rs1, 4, rd)
SRL = lambda rd, rs1, rs2: enc_r(0x00, rs2, rs1, 5, rd)
SRA = lambda rd, rs1, rs2: enc_r(0x20, rs2, rs1, 5, rd)
OR = lambda rd, rs1, rs2: enc_r(0x00, rs2, rs1, 6, rd)
AND = lambda rd, rs1, rs2: enc_r(0x00, rs2, rs1, 7, rd)

ADDI = lambda rd, rs1, imm: enc_i(imm, rs1, 0, rd, 0x13)
SLTI = lambda rd, rs1, imm: enc_i(imm, rs1, 2, rd, 0x13)
SLTIU = lambda rd, rs1, imm: enc_i(imm, rs1, 3, rd, 0x13)
XORI = lambda rd, rs1, imm: enc_i(imm, rs1, 4, rd, 0x13)
ORI = lambda rd, rs1, imm: enc_i(imm, rs1, 6, rd, 0x13)
ANDI = lambda rd, rs1, imm: enc_i(imm, rs1, 7, rd, 0x13)
SLLI = lambda rd, rs1, sh: enc_i(sh & 0x1F, rs1, 1, rd, 0x13)
SRLI = lambda rd, rs1, sh: enc_i(sh & 0x1F, rs1, 5, rd, 0x13)
SRAI = lambda rd, rs1, sh: enc_i(0x400 | (sh & 0x1F), rs1, 5, rd, 0x13)

LB = lambda rd, rs1, imm: enc_i(imm, rs1, 0, rd, 0x03)
LH = lambda rd, rs1, imm: enc_i(imm, rs1, 1, rd, 0x03)
LW = lambda rd, rs1, imm: enc_i(imm, rs1, 2, rd, 0x03)
LBU = lambda rd, rs1, imm: enc_i(imm, rs1, 4, rd, 0x03)
LHU = lambda rd, rs1, imm: enc_i(imm, rs1, 5, rd, 0x03)

SB = lambda rs2, rs1, imm: enc_s(imm, rs2, rs1, 0)
SH = lambda rs2, rs1, imm: enc_s(imm, rs2, rs1, 1)
SW = lambda rs2, rs1, imm: enc_s(imm, rs2, rs1, 2)

BEQ = lambda rs1, rs2, imm: enc_b(imm, rs2, rs1, 0)
BNE = lambda rs1, rs2, imm: enc_b(imm, rs2, rs1, 1)
BLT = lambda rs1, rs2, imm: enc_b(imm, rs2, rs1, 4)
BGE = lambda rs1, rs2, imm: enc_b(imm, rs2, rs1, 5)
BLTU = lambda rs1, rs2, imm: enc_b(imm, rs2, rs1, 6)
BGEU = lambda rs1, rs2, imm: enc_b(imm, rs2, rs1, 7)

LUI = lambda rd, imm20: enc_u(imm20, rd, 0x37)
AUIPC = lambda rd, imm20: enc_u(imm20, rd, 0x17)
JAL = lambda rd, imm: enc_j(imm, rd)
JALR = lambda rd, rs1, imm: enc_i(imm, rs1, 0, rd, 0x67)


def _directed_suites() -> list[tuple[str, str, list[int]]]:
    return [
        ("T01_x0_protection", "Bảo vệ x0 cứng bằng 0 qua mọi lệnh ghi", [
            ADDI(0, 0, 123),
            LUI(0, 0xABCDE),
            AUIPC(0, 0x123),
            ADDI(1, 0, 77),
            ADD(0, 1, 1),
            ADD(2, 0, 1),
        ]),
        ("T02_rtype_arith", "Kiểm chứng nhóm R-type ADD, SUB, SLT, SLTU", [
            ADDI(1, 0, 25),
            ADDI(2, 0, -10),
            ADD(3, 1, 2),
            SUB(4, 1, 2),
            SLT(5, 2, 1),
            SLT(6, 1, 2),
            SLTU(7, 2, 1),
            SLTU(8, 1, 2),
        ]),
        ("T03_rtype_logic_shift", "Kiểm chứng AND, OR, XOR, SLL, SRL, SRA", [
            ADDI(1, 0, -64),
            ADDI(2, 0, 3),
            ADDI(3, 0, 0x55),
            AND(4, 1, 3),
            OR(5, 1, 3),
            XOR(6, 1, 3),
            SLL(7, 3, 2),
            SRL(8, 1, 2),
            SRA(9, 1, 2),
        ]),
        ("T04_itype_alu", "Kiểm chứng ADDI, SLTI, SLTIU, XORI, ORI, ANDI", [
            ADDI(1, 0, -15),
            SLTI(2, 1, 0),
            SLTI(3, 1, -20),
            SLTIU(4, 1, 10),
            SLTIU(5, 0, 10),
            XORI(6, 1, 0x0FF),
            ORI(7, 1, 0x0F),
            ANDI(8, 1, 0x0F),
        ]),
        ("T05_itype_shifts", "Kiểm chứng SLLI, SRLI, SRAI trên số dương và âm", [
            ADDI(1, 0, -32),
            ADDI(2, 0, 19),
            SLLI(3, 2, 4),
            SRLI(4, 1, 3),
            SRAI(5, 1, 3),
            SRLI(6, 2, 1),
            SRAI(7, 2, 1),
        ]),
        ("T06_lui_auipc", "Kiểm chứng LUI và AUIPC (nạp 20 bit cao + PC hiện tại)", [
            LUI(1, 0x12345),
            AUIPC(2, 0x00010),
            ADDI(3, 1, 0x678),
            ADD(4, 2, 3),
        ]),
        ("T07_mem_word_sw_lw", "Kiểm chứng SW và LW trên nhiều địa chỉ RAM", [
            LUI(1, 0xCAFE0),
            ADDI(1, 1, 0x123),
            ADDI(2, 0, -999),
            SW(1, 0, 0),
            SW(2, 0, 12),
            LW(3, 0, 0),
            LW(4, 0, 12),
            ADD(5, 3, 4),
        ]),
        ("T08_mem_half_sh_lh_lhu", "Kiểm chứng SH, LH (có dấu), LHU (không dấu)", [
            ADDI(1, 0, -5),
            ADDI(2, 0, 0x3AB),
            SH(1, 0, 0),
            SH(2, 0, 2),
            LH(3, 0, 0),
            LHU(4, 0, 0),
            LH(5, 0, 2),
            LHU(6, 0, 2),
        ]),
        ("T09_mem_byte_sb_lb_lbu", "Kiểm chứng SB, LB (có dấu), LBU (không dấu) cả 4 byte lane", [
            ADDI(1, 0, -12),
            ADDI(2, 0, 0x5A),
            SB(1, 0, 0),
            SB(2, 0, 1),
            SB(1, 0, 2),
            SB(2, 0, 3),
            LB(3, 0, 0),
            LBU(4, 0, 0),
            LB(5, 0, 1),
            LBU(6, 0, 2),
            LW(7, 0, 0),
        ]),
        ("T10_fwd_ex_to_ex", "Kiểm chứng Forwarding EX/MEM -> EX đạt 0 stall", [
            ADDI(1, 0, 10),
            ADD(2, 1, 1),
            ADD(3, 2, 1),
            SUB(4, 3, 2),
            XOR(5, 4, 3),
        ]),
        ("T11_fwd_memwb_to_ex", "Kiểm chứng Forwarding MEM/WB -> EX (khoảng cách 2 lệnh)", [
            ADDI(1, 0, 7),
            ADDI(2, 0, 11),
            ADD(3, 1, 2),
            ADDI(4, 0, 99),
            ADD(5, 3, 1),
        ]),
        ("T12_fwd_wb_to_mem_lw_sw", "Kiểm chứng Forwarding WB -> MEM cho cặp LW theo sau SW", [
            ADDI(1, 0, 0x222),
            SW(1, 0, 0),
            LW(2, 0, 0),
            SW(2, 0, 8),
            LW(3, 0, 8),
        ]),
        ("T13_fwd_wb_to_id_bypass", "Kiểm chứng Bypass nội bộ WB -> ID trong REG_FILE (khoảng cách 3 chu kỳ)", [
            ADDI(1, 0, 42),
            ADDI(10, 0, 1),
            ADDI(11, 0, 2),
            ADD(2, 1, 10),
        ]),
        ("T14_load_use_stall", "Kiểm chứng phát hiện Load-Use Hazard (đúng 1 nhịp stall)", [
            ADDI(1, 0, 55),
            SW(1, 0, 4),
            LW(2, 0, 4),
            ADD(3, 2, 1),
            SUB(4, 3, 2),
        ]),
        ("T15_no_false_stall_non_consumer", "Kiểm chứng không phát sinh stall giả với LUI/AUIPC/JAL", [
            ADDI(1, 0, 33),
            SW(1, 0, 16),
            LW(2, 0, 16),
            LUI(3, 0x00001),
            ADD(4, 2, 3),
        ]),
        ("T16_branches_all_6", "Kiểm chứng đủ 6 lệnh rẽ nhánh BEQ, BNE, BLT, BGE, BLTU, BGEU", [
            ADDI(1, 0, -5),
            ADDI(2, 0, 5),
            BEQ(1, 1, 8),
            ADDI(10, 0, 111),   # bị flush
            BNE(1, 2, 8),
            ADDI(11, 0, 111),   # bị flush
            BLT(1, 2, 8),
            ADDI(12, 0, 111),   # bị flush
            BGE(2, 1, 8),
            ADDI(13, 0, 111),   # bị flush
            BLTU(2, 1, 8),      # 5 <u 0xFFFFFFFB -> taken
            ADDI(14, 0, 111),   # bị flush
            BGEU(1, 2, 8),      # 0xFFFFFFFB >=u 5 -> taken
            ADDI(15, 0, 111),   # bị flush
            BEQ(1, 2, 8),       # not taken
            ADDI(16, 0, 222),   # được thực thi
        ]),
        ("T17_jump_jal_jalr", "Kiểm chứng nhảy không điều kiện JAL và JALR (có xóa bit LSB)", [
            JAL(1, 8),
            ADDI(10, 0, 999),   # bị flush
            ADDI(2, 0, 28),     # PC = 0x08 -> trỏ tới lệnh tại 0x1C (28)
            JALR(3, 2, 1),      # target = (28 + 1) & ~1 = 28 (0x1C)
            ADDI(11, 0, 888),   # bị flush
            ADDI(12, 0, 777),   # bị flush
            ADDI(13, 0, 666),   # PC = 0x18 -> NOP/bỏ qua nếu JALR nhảy qua
            ADDI(4, 0, 55),     # PC = 0x1C (28): đích JALR
        ]),
        ("T18_fibonacci_stress", "Kiểm chứng chương trình gốc 25 lệnh tính Fibonacci F(6)=8", [
            ADDI(1, 0, 5),
            ADDI(2, 0, 3),
            ADD(3, 1, 2),
            SUB(4, 1, 2),
            AND(5, 1, 2),
            OR(6, 1, 2),
            XOR(7, 1, 2),
            SLL(8, 1, 2),
            SLT(9, 2, 1),
            SW(3, 0, 0),
            LW(10, 0, 0),
            ADD(11, 10, 1),
            ADDI(12, 0, 0x123),
            SH(12, 0, 4),
            LHU(13, 0, 4),
            ADDI(14, 0, 0),
            ADDI(15, 0, 1),
            ADDI(16, 0, 5),
            ADD(17, 14, 15),
            ADD(14, 15, 0),
            ADD(15, 17, 0),
            ADDI(16, 16, -1),
            BNE(16, 0, -16),
            ADDI(18, 0, 100),
        ]),
    ]


def _gen_random_program(seed: int, n_inst: int = 500) -> list[int]:
    rng = random.Random(seed)
    instrs: list[int] = []
    # Seed initial values in x1..x7 so early instructions have rich bits
    for r in range(1, 8):
        instrs.append(ADDI(r, 0, rng.randint(-512, 511)))

    # Reserve exact room for (n_inst - 7) more random ops to hit total n_inst body ops
    body_count = n_inst - len(instrs)
    r_ops = [ADD, SUB, SLL, SLT, SLTU, XOR, SRL, SRA, OR, AND]
    i_alu_ops = [ADDI, SLTI, SLTIU, XORI, ORI, ANDI]
    i_sh_ops = [SLLI, SRLI, SRAI]
    br_ops = [BEQ, BNE, BLT, BGE, BLTU, BGEU]

    for idx in range(body_count):
        remaining = body_count - idx
        rd = rng.randint(1, 31)
        rs1 = rng.randint(0, 31)
        rs2 = rng.randint(0, 31)

        cat = rng.choices(
            ["R", "I_ALU", "I_SH", "UPPER", "MEM_LD", "MEM_ST", "BR", "JAL"],
            weights=[30, 22, 8, 8, 12, 10, 7, 3],
            k=1,
        )[0]

        if cat == "BR" and remaining > 4:
            # Safe forward-only branch (8 or 12 bytes forward, never past halt)
            off = rng.choice([8, 12]) if remaining > 5 else 8
            op = rng.choice(br_ops)
            instrs.append(op(rs1, rs2, off))
        elif cat == "JAL" and remaining > 4:
            off = rng.choice([8, 12]) if remaining > 5 else 8
            instrs.append(JAL(rd, off))
        elif cat == "R":
            op = rng.choice(r_ops)
            instrs.append(op(rd, rs1, rs2))
        elif cat == "I_ALU":
            op = rng.choice(i_alu_ops)
            instrs.append(op(rd, rs1, rng.randint(-2048, 2047)))
        elif cat == "I_SH":
            op = rng.choice(i_sh_ops)
            instrs.append(op(rd, rs1, rng.randint(0, 31)))
        elif cat == "UPPER":
            if rng.random() < 0.5:
                instrs.append(LUI(rd, rng.randint(0, 0xFFFFF)))
            else:
                instrs.append(AUIPC(rd, rng.randint(0, 0xFFFFF)))
        elif cat == "MEM_LD":
            l_kind = rng.choice(["LW", "LH", "LHU", "LB", "LBU"])
            if l_kind == "LW":
                instrs.append(LW(rd, 0, rng.randrange(0, 256, 4)))
            elif l_kind == "LH":
                instrs.append(LH(rd, 0, rng.randrange(0, 256, 2)))
            elif l_kind == "LHU":
                instrs.append(LHU(rd, 0, rng.randrange(0, 256, 2)))
            elif l_kind == "LB":
                instrs.append(LB(rd, 0, rng.randint(0, 255)))
            else:
                instrs.append(LBU(rd, 0, rng.randint(0, 255)))
        else:  # MEM_ST
            s_kind = rng.choice(["SW", "SH", "SB"])
            if s_kind == "SW":
                instrs.append(SW(rs2, 0, rng.randrange(0, 256, 4)))
            elif s_kind == "SH":
                instrs.append(SH(rs2, 0, rng.randrange(0, 256, 2)))
            else:
                instrs.append(SB(rs2, 0, rng.randint(0, 255)))

    return instrs


def generate_all() -> dict:
    suites = []

    for name, desc, body in _directed_suites():
        words = list(body) + [NOP, NOP]
        halt_idx = len(words)
        words.append(HALT)
        hex_path = STIM_DIR / f"{name}.hex"
        hex_path.write_text("\n".join(f"{w:08x}" for w in words) + "\n", encoding="utf-8")
        suites.append({
            "name": name,
            "category": "directed",
            "description": desc,
            "instruction_count": len(body),
            "halt_pc": halt_idx * 4,
            "halt_pc_hex": f"0x{halt_idx * 4:08x}",
            "hex_file": str(hex_path),
        })

    for seed in (42, 1337, 2026):
        name = f"rand_seed_{seed}"
        body = _gen_random_program(seed, n_inst=500)
        words = list(body) + [NOP, NOP]
        halt_idx = len(words)
        words.append(HALT)
        hex_path = STIM_DIR / f"{name}.hex"
        hex_path.write_text("\n".join(f"{w:08x}" for w in words) + "\n", encoding="utf-8")
        suites.append({
            "name": name,
            "category": "random",
            "description": f"500 lệnh RV32I ngẫu nhiên (seed={seed})",
            "instruction_count": len(body),
            "halt_pc": halt_idx * 4,
            "halt_pc_hex": f"0x{halt_idx * 4:08x}",
            "hex_file": str(hex_path),
        })

    manifest = {
        "total_directed": sum(1 for s in suites if s["category"] == "directed"),
        "total_random_suites": sum(1 for s in suites if s["category"] == "random"),
        "total_random_instructions": sum(s["instruction_count"] for s in suites if s["category"] == "random"),
        "suites": suites,
    }
    (STIM_DIR / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
    return manifest


if __name__ == "__main__":
    m = generate_all()
    print(f"Generated {m['total_directed']} directed suites + {m['total_random_suites']} random suites ({m['total_random_instructions']} random instructions).")
