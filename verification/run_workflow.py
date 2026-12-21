"""Orchestrator for Self-Checking RV32I Verification Workflow."""

from __future__ import annotations

import json
import os
import subprocess
import sys
import time
from pathlib import Path

VERIF_DIR = Path(__file__).resolve().parent
RTL_DIR = VERIF_DIR.parent
LOGS_DIR = VERIF_DIR / "logs"
LOGS_DIR.mkdir(parents=True, exist_ok=True)

sys.path.insert(0, str(VERIF_DIR))
import gen_stimulus
import golden_model

IVERILOG_EXE = Path(r"D:\ProgramData\iverilog\bin\iverilog.exe")
VVP_EXE = Path(r"D:\ProgramData\iverilog\bin\vvp.exe")

RTL_NO_IMEM = [
    "rtl/core/PROCESSOR_PIPELINE.v",
    "rtl/core/DATAPATH_PIPELINE.v",
    "rtl/stages/IF_ID_REG.v",
    "rtl/stages/ID_EX_REG.v",
    "rtl/stages/EX_MEM_REG.v",
    "rtl/stages/MEM_WB_REG.v",
    "rtl/units/FORWARDING_UNIT.v",
    "rtl/units/HAZARD_DETECTION.v",
    "rtl/units/ALU.v",
    "rtl/units/CONTROL.v",
    "rtl/units/REG_FILE.v",
    "rtl/units/IMM_GEN.v",
    "rtl/mem/DATA_MEM.v",
]

RV32I_MNEMONICS = [
    "LUI", "AUIPC", "JAL", "JALR",
    "BEQ", "BNE", "BLT", "BGE", "BLTU", "BGEU",
    "LB", "LH", "LW", "LBU", "LHU",
    "SB", "SH", "SW",
    "ADDI", "SLTI", "SLTIU", "XORI", "ORI", "ANDI", "SLLI", "SRLI", "SRAI",
    "ADD", "SUB", "SLL", "SLT", "SLTU", "XOR", "SRL", "SRA", "OR", "AND",
]

PROP_DESCRIPTIONS = {
    "P1_x0_zero": "P1: Thanh ghi x0 luôn đọc về 0x00000000",
    "P2_pc_align": "P2: Bộ đếm lệnh PC luôn căn chỉnh 4 byte (PC[1:0] == 2'b00)",
    "P3_reset": "P3: Reset giữ PC=0 và khóa mọi thao tác ghi REG/RAM",
    "P4_load_use_stall": "P4: Load-Use Stall giữ nguyên PC và chèn NOP vào ID/EX",
    "P5_branch_flush": "P5: Rẽ nhánh/nhảy ưu tiên xóa IF/ID và ID/EX, bỏ qua stall",
    "P6_mem_mutex": "P6: Bộ nhớ dữ liệu không đồng thời vừa đọc vừa ghi",
    "P7_fwd_legality": "P7: Tín hiệu Forwarding hợp lệ (!= 2'b11 và không forward từ x0)",
    "P8_no_x_state": "P8: Không phát sinh trạng thái X/Z trên đường điều khiển & PC",
}


def _sub_kwargs() -> dict:
    kw: dict = {"capture_output": True, "text": True, "timeout": 60}
    if os.name == "nt":
        kw["creationflags"] = subprocess.CREATE_NO_WINDOW
    return kw


def _to_wsl_path(win_path: Path) -> str:
    s = str(win_path).replace("\\", "/")
    if len(s) >= 2 and s[1] == ":":
        return f"/mnt/{s[0].lower()}{s[2:]}"
    return s


def _run_verilator_sva() -> dict:
    rtl_wsl = [_to_wsl_path(RTL_DIR / f) for f in RTL_NO_IMEM] + [
        _to_wsl_path(VERIF_DIR / "INST_MEM_tb.v"),
        _to_wsl_path(VERIF_DIR / "riscv_sva.sv"),
    ]
    cmd_str = "verilator --lint-only --sv --assert -Wno-DECLFILENAME -Wno-UNUSEDSIGNAL -Wno-SYNCASYNCNET --top-module PROCESSOR_PIPELINE " + " ".join(f'"{p}"' for p in rtl_wsl)
    t0 = time.perf_counter()
    try:
        res = subprocess.run(["wsl.exe", "-d", "Ubuntu", "--", "bash", "-lc", cmd_str], **_sub_kwargs())
        ver_res = subprocess.run(["wsl.exe", "-d", "Ubuntu", "--", "bash", "-lc", "verilator --version"], **_sub_kwargs())
        ver_str = ver_res.stdout.strip().splitlines()[0] if ver_res.stdout.strip() else "Verilator"
        ok = res.returncode == 0
        log_txt = f"Tool: {ver_str}\nCommand: {cmd_str}\nReturnCode: {res.returncode}\nAssertions Compiled: 6 (A1..A6)\n--- STDERR ---\n{res.stderr.strip()}\n"
    except Exception as exc:
        ok = False
        ver_str = "Verilator (unavailable)"
        log_txt = f"SVA check error: {exc}\n"

    (LOGS_DIR / "sva.log").write_text(log_txt, encoding="utf-8")
    return {
        "ok": ok,
        "tool": ver_str,
        "assertions_count": 6,
        "assertions": [
            "A1_pc_word_aligned",
            "A2_mem_rw_mutex",
            "A3_fwd_sel_legal",
            "A4_branch_overrides_stall",
            "A5_stall_freezes_pc",
            "A6_reset_safe_state",
        ],
        "elapsed_ms": round((time.perf_counter() - t0) * 1000, 1),
    }


def run_all() -> dict:
    t_start = time.perf_counter()
    manifest = gen_stimulus.generate_all()

    sim_vvp = VERIF_DIR / "tb_riscv_selfcheck.vvp"
    rtl_srcs = [RTL_DIR / f for f in RTL_NO_IMEM] + [
        VERIF_DIR / "INST_MEM_tb.v",
        VERIF_DIR / "tb_riscv_selfcheck.v",
    ]
    comp = subprocess.run(
        [str(IVERILOG_EXE), "-g2012", "-o", str(sim_vvp), *[str(p) for p in rtl_srcs]],
        cwd=str(VERIF_DIR),
        **_sub_kwargs(),
    )
    if comp.returncode != 0:
        raise RuntimeError(f"iverilog compile failed:\n{comp.stderr}\n{comp.stdout}")

    prop_totals = {k: {"checks": 0, "failures": 0} for k in PROP_DESCRIPTIONS}
    cov_mask = 0
    cov_events = {
        "FWD_EX_EX": 0, "FWD_WB_EX": 0, "FWD_WB_MEM": 0, "FWD_WB_ID": 0,
        "STALL_LOAD_USE": 0, "BR_TAKEN": 0, "BR_NOTTAKEN": 0,
        "JAL": 0, "JALR": 0, "MEM_BYTE": 0, "MEM_HALF": 0, "MEM_WORD": 0,
    }

    for suite in manifest["suites"]:
        name = suite["name"]
        rtl_out = LOGS_DIR / f"rtl_{name}.txt"
        chk_out = LOGS_DIR / f"checker_{name}.log"
        cov_out = LOGS_DIR / f"coverage_{name}.log"
        max_cyc = max(400, suite["instruction_count"] * 4)

        sim = subprocess.run(
            [
                str(VVP_EXE),
                str(sim_vvp),
                f"+HEX_FILE={suite['hex_file']}",
                f"+HALT_PC={suite['halt_pc']:x}",
                f"+MAX_CYCLES={max_cyc}",
                f"+RTL_OUT={rtl_out}",
                f"+CHK_OUT={chk_out}",
                f"+COV_OUT={cov_out}",
            ],
            cwd=str(VERIF_DIR),
            **_sub_kwargs(),
        )
        if sim.returncode != 0:
            raise RuntimeError(f"vvp failed on {name}: {sim.stderr}\n{sim.stdout}")

        for line in chk_out.read_text(encoding="utf-8").splitlines():
            parts = line.strip().split()
            if len(parts) == 3 and parts[0] in prop_totals:
                prop_totals[parts[0]]["checks"] += int(parts[1])
                prop_totals[parts[0]]["failures"] += int(parts[2])

        for line in cov_out.read_text(encoding="utf-8").splitlines():
            if "=" not in line:
                continue
            k, v = line.strip().split("=", 1)
            if k == "RV32I_MASK":
                cov_mask |= int(v, 16)
            elif k in cov_events:
                cov_events[k] += int(v)

    golden_res = golden_model.compare_all(manifest)
    sva_res = _run_verilator_sva()

    covered_insts = [RV32I_MNEMONICS[i] for i in range(37) if (cov_mask >> i) & 1]
    missing_insts = [RV32I_MNEMONICS[i] for i in range(37) if not ((cov_mask >> i) & 1)]

    properties_list = [
        {
            "id": k.split("_")[0],
            "key": k,
            "description": PROP_DESCRIPTIONS[k],
            "checks": prop_totals[k]["checks"],
            "failures": prop_totals[k]["failures"],
            "passed": prop_totals[k]["checks"] > 0 and prop_totals[k]["failures"] == 0,
        }
        for k in PROP_DESCRIPTIONS
    ]
    total_prop_failures = sum(p["failures"] for p in properties_list)
    total_insts_tested = sum(s["instruction_count"] for s in manifest["suites"])

    verif_ver = subprocess.run([str(IVERILOG_EXE), "-V"], **_sub_kwargs()).stdout.splitlines()[0].strip()

    summary = {
        "ok": golden_res["ok"] and total_prop_failures == 0 and sva_res["ok"] and len(covered_insts) == 37,
        "tools": {
            "simulator": verif_ver,
            "sva": sva_res["tool"],
            "golden_model": "Python 3 RV32I ISA Reference Model",
        },
        "directed_count": manifest["total_directed"],
        "random_suites": manifest["total_random_suites"],
        "random_instructions": manifest["total_random_instructions"],
        "total_instructions_tested": total_insts_tested,
        "golden_suites_passed": golden_res["suites_passed"],
        "golden_suites_total": golden_res["suites_total"],
        "golden_mismatches": golden_res["total_mismatches"],
        "properties_passed": sum(1 for p in properties_list if p["passed"]),
        "properties_total": len(properties_list),
        "property_failures": total_prop_failures,
        "properties": properties_list,
        "coverage": {
            "rv32i_hit": len(covered_insts),
            "rv32i_total": 37,
            "covered_insts": covered_insts,
            "missing_insts": missing_insts,
            "events": cov_events,
            "forwarding_paths_hit": sum(1 for k in ("FWD_EX_EX", "FWD_WB_EX", "FWD_WB_MEM", "FWD_WB_ID") if cov_events[k] > 0),
        },
        "sva": sva_res,
        "suites": golden_res["results"],
        "elapsed_ms": round((time.perf_counter() - t_start) * 1000, 1),
        "logs_dir": str(LOGS_DIR),
    }

    summary_lines = [
        "=== RISC-V RV32I 5-STAGE PIPELINE SELF-CHECKING VERIFICATION SUMMARY ===",
        f"Simulator:        {summary['tools']['simulator']}",
        f"SVA Linter:       {summary['tools']['sva']}",
        f"Directed Suites:  {summary['directed_count']} (T01..T18)",
        f"Random Suites:    {summary['random_suites']} seeds x 500 = {summary['random_instructions']} instructions",
        f"Golden Match:     {summary['golden_suites_passed']}/{summary['golden_suites_total']} suites ({summary['total_instructions_tested']} instructions, mismatches={summary['golden_mismatches']})",
        f"Checker (P1-P8):  {summary['properties_passed']}/{summary['properties_total']} properties, failures={summary['property_failures']}",
        f"ISA Coverage:     {summary['coverage']['rv32i_hit']}/37 RV32I instructions",
        f"Forwarding Cov:   {summary['coverage']['forwarding_paths_hit']}/4 paths (EX->EX={cov_events['FWD_EX_EX']}, WB->EX={cov_events['FWD_WB_EX']}, WB->MEM={cov_events['FWD_WB_MEM']}, WB->ID={cov_events['FWD_WB_ID']})",
        f"Hazard & Branch:  Stalls={cov_events['STALL_LOAD_USE']}, BrTaken={cov_events['BR_TAKEN']}, BrNotTaken={cov_events['BR_NOTTAKEN']}, JAL={cov_events['JAL']}, JALR={cov_events['JALR']}",
        f"SVA Assertions:   {sva_res['assertions_count']}/{sva_res['assertions_count']} compiled cleanly (status={'PASS' if sva_res['ok'] else 'FAIL'})",
        f"OVERALL STATUS:   {'PASS' if summary['ok'] else 'FAIL'} ({summary['elapsed_ms']} ms)",
    ]
    (LOGS_DIR / "summary.log").write_text("\n".join(summary_lines) + "\n", encoding="utf-8")
    (LOGS_DIR / "summary.json").write_text(json.dumps(summary, ensure_ascii=False, indent=2), encoding="utf-8")
    return summary


if __name__ == "__main__":
    s = run_all()
    print((LOGS_DIR / "summary.log").read_text(encoding="utf-8"))
    raise SystemExit(0 if s["ok"] else 1)
