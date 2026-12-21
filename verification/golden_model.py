"""Independent Python RV32I Golden Reference Simulator & RTL Comparator."""

from __future__ import annotations

import json
import re
from pathlib import Path

VERIF_DIR = Path(__file__).resolve().parent
LOGS_DIR = VERIF_DIR / "logs"


def _u32(v: int) -> int:
    return v & 0xFFFFFFFF


def _s32(v: int) -> int:
    u = _u32(v)
    return u - 0x100000000 if (u & 0x80000000) else u


def _sext(val: int, bits: int) -> int:
    sign = 1 << (bits - 1)
    mask = (1 << bits) - 1
    v = val & mask
    return v - (1 << bits) if (v & sign) else v


def simulate_rv32i(hex_file: Path, halt_pc: int, max_steps: int = 5000) -> dict:
    rom = [0x00000013] * 1024
    for idx, line in enumerate(hex_file.read_text(encoding="utf-8").splitlines()):
        s = line.strip()
        if s and idx < 1024:
            rom[idx] = int(s, 16)

    regs = [0] * 32
    ram = [0] * 64
    pc = 0
    steps = 0

    while steps < max_steps:
        if pc == halt_pc:
            break
        word_idx = (pc >> 2) & 0x3FF
        inst = rom[word_idx] if (pc & 0xFFFFF000) == 0 else 0x00000013
        steps += 1

        op = inst & 0x7F
        rd = (inst >> 7) & 0x1F
        f3 = (inst >> 12) & 0x7
        rs1 = (inst >> 15) & 0x1F
        rs2 = (inst >> 20) & 0x1F
        f7b = (inst >> 30) & 0x1
        next_pc = _u32(pc + 4)

        if op == 0x33:  # R-type
            a, b = regs[rs1], regs[rs2]
            sa, sb = _s32(a), _s32(b)
            sh = b & 0x1F
            if f3 == 0:
                res = _u32(a - b) if f7b else _u32(a + b)
            elif f3 == 1:
                res = _u32(a << sh)
            elif f3 == 2:
                res = 1 if sa < sb else 0
            elif f3 == 3:
                res = 1 if a < b else 0
            elif f3 == 4:
                res = a ^ b
            elif f3 == 5:
                res = _u32(sa >> sh) if f7b else (a >> sh)
            elif f3 == 6:
                res = a | b
            elif f3 == 7:
                res = a & b
            else:
                res = 0
            if rd != 0:
                regs[rd] = res

        elif op == 0x13:  # I-type ALU
            a = regs[rs1]
            sa = _s32(a)
            imm = _sext((inst >> 20) & 0xFFF, 12)
            uimm = _u32(imm)
            sh = (inst >> 20) & 0x1F
            if f3 == 0:
                res = _u32(a + uimm)
            elif f3 == 1:
                res = _u32(a << sh)
            elif f3 == 2:
                res = 1 if sa < imm else 0
            elif f3 == 3:
                res = 1 if a < uimm else 0
            elif f3 == 4:
                res = a ^ uimm
            elif f3 == 5:
                res = _u32(sa >> sh) if f7b else (a >> sh)
            elif f3 == 6:
                res = a | uimm
            elif f3 == 7:
                res = a & uimm
            else:
                res = 0
            if rd != 0:
                regs[rd] = res

        elif op == 0x03:  # Load
            imm = _sext((inst >> 20) & 0xFFF, 12)
            addr = _u32(regs[rs1] + _u32(imm))
            addr_valid = (addr & 0xFFFFFF00) == 0
            word = ram[(addr >> 2) & 0x3F] if addr_valid else 0
            boff = addr & 0x3
            half = (word >> 16) & 0xFFFF if (boff & 0x2) else (word & 0xFFFF)
            byte = (half >> 8) & 0xFF if (boff & 0x1) else (half & 0xFF)
            if f3 == 0:
                res = _u32(_sext(byte, 8))
            elif f3 == 1:
                res = _u32(_sext(half, 16))
            elif f3 == 2:
                res = word
            elif f3 == 4:
                res = byte
            elif f3 == 5:
                res = half
            else:
                res = 0
            if rd != 0:
                regs[rd] = res

        elif op == 0x23:  # Store
            imm_raw = (((inst >> 25) & 0x7F) << 5) | ((inst >> 7) & 0x1F)
            imm = _sext(imm_raw, 12)
            addr = _u32(regs[rs1] + _u32(imm))
            val = regs[rs2]
            if (addr & 0xFFFFFF00) == 0:
                widx = (addr >> 2) & 0x3F
                boff = addr & 0x3
                w = ram[widx]
                if f3 == 0:
                    shift = boff * 8
                    w = (w & ~(0xFF << shift)) | ((val & 0xFF) << shift)
                elif f3 == 1:
                    shift = 16 if (boff & 0x2) else 0
                    w = (w & ~(0xFFFF << shift)) | ((val & 0xFFFF) << shift)
                elif f3 == 2:
                    w = val
                ram[widx] = _u32(w)

        elif op == 0x63:  # Branch
            imm_raw = (((inst >> 31) & 1) << 12) | (((inst >> 7) & 1) << 11) | (((inst >> 25) & 0x3F) << 5) | (((inst >> 8) & 0xF) << 1)
            imm = _sext(imm_raw, 13)
            a, b = regs[rs1], regs[rs2]
            sa, sb = _s32(a), _s32(b)
            taken = (
                (f3 == 0 and a == b)
                or (f3 == 1 and a != b)
                or (f3 == 4 and sa < sb)
                or (f3 == 5 and sa >= sb)
                or (f3 == 6 and a < b)
                or (f3 == 7 and a >= b)
            )
            if taken:
                next_pc = _u32(pc + _u32(imm))

        elif op == 0x6F:  # JAL
            imm_raw = (((inst >> 31) & 1) << 20) | (((inst >> 12) & 0xFF) << 12) | (((inst >> 20) & 1) << 11) | (((inst >> 21) & 0x3FF) << 1)
            imm = _sext(imm_raw, 21)
            if rd != 0:
                regs[rd] = _u32(pc + 4)
            next_pc = _u32(pc + _u32(imm))

        elif op == 0x67:  # JALR
            imm = _sext((inst >> 20) & 0xFFF, 12)
            tgt = _u32(regs[rs1] + _u32(imm)) & 0xFFFFFFFE
            if rd != 0:
                regs[rd] = _u32(pc + 4)
            next_pc = tgt

        elif op == 0x37:  # LUI
            if rd != 0:
                regs[rd] = inst & 0xFFFFF000

        elif op == 0x17:  # AUIPC
            if rd != 0:
                regs[rd] = _u32(pc + (inst & 0xFFFFF000))

        pc = next_pc

    return {"regs": regs, "ram": ram, "steps": steps, "halt_reached": pc == halt_pc}


def parse_rtl_dump(dump_path: Path) -> tuple[list[int], list[int], int]:
    regs = [0] * 32
    ram = [0] * 64
    final_pc = 0
    for line in dump_path.read_text(encoding="utf-8").splitlines():
        m_pc = re.match(r"^FINAL_PC=([0-9a-fA-F]{8})$", line.strip())
        if m_pc:
            final_pc = int(m_pc.group(1), 16)
            continue
        m_x = re.match(r"^X(\d{2})=([0-9a-fA-F]{8})$", line.strip())
        if m_x:
            regs[int(m_x.group(1))] = int(m_x.group(2), 16)
            continue
        m_m = re.match(r"^MEM(\d{2})=([0-9a-fA-F]{8})$", line.strip())
        if m_m:
            ram[int(m_m.group(1))] = int(m_m.group(2), 16)
    return regs, ram, final_pc


def compare_all(manifest: dict) -> dict:
    results = []
    lines = []
    total_mismatches = 0

    for suite in manifest["suites"]:
        name = suite["name"]
        rtl_file = LOGS_DIR / f"rtl_{name}.txt"
        rtl_regs, rtl_ram, final_pc = parse_rtl_dump(rtl_file)
        gold = simulate_rv32i(Path(suite["hex_file"]), suite["halt_pc"])

        diffs = []
        for idx in range(32):
            if rtl_regs[idx] != gold["regs"][idx]:
                diffs.append(f"x{idx}: RTL=0x{rtl_regs[idx]:08x} vs GOLD=0x{gold['regs'][idx]:08x}")
        for idx in range(64):
            if rtl_ram[idx] != gold["ram"][idx]:
                diffs.append(f"ram[{idx}]: RTL=0x{rtl_ram[idx]:08x} vs GOLD=0x{gold['ram'][idx]:08x}")

        passed = len(diffs) == 0 and gold["halt_reached"] and final_pc >= suite["halt_pc"]
        if not passed:
            total_mismatches += max(1, len(diffs))

        status = "PASS" if passed else "FAIL"
        lines.append(
            f"[{status}] {name:30s} | inst={suite['instruction_count']:3d} | "
            f"gold_steps={gold['steps']:3d} | pc=0x{final_pc:08x} | diffs={len(diffs)}"
        )
        for d in diffs[:5]:
            lines.append(f"       MISMATCH: {d}")

        results.append({
            "name": name,
            "category": suite["category"],
            "description": suite["description"],
            "instruction_count": suite["instruction_count"],
            "gold_steps": gold["steps"],
            "final_pc_hex": f"0x{final_pc:08x}",
            "passed": passed,
            "diff_count": len(diffs),
            "diffs": diffs[:5],
        })

    (LOGS_DIR / "golden.log").write_text("\n".join(lines) + "\n", encoding="utf-8")
    return {
        "ok": total_mismatches == 0,
        "total_mismatches": total_mismatches,
        "suites_passed": sum(1 for r in results if r["passed"]),
        "suites_total": len(results),
        "results": results,
    }
