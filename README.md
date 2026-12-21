# RISC-V RV32I 5-Stage Pipeline — Semi-Custom ASIC & FPGA Project

Dự án thiết kế, kiểm chứng và hiện thực lõi vi xử lý **RISC-V RV32I đường ống 5 tầng** (`IF → ID → EX → MEM → WB`) theo cấu trúc thư mục chuẩn **Semi-Custom ASIC (RTL-to-GDSII)** trên tiến trình **Nangate 45 nm**, kết hợp nhánh tổng hợp đối chiếu trên **FPGA Altera Cyclone II (DE2)**.

---

## 1. Tổng quan & Thông số chính

| Hạng mục | Thông số đạt được |
| :--- | :--- |
| **Tập lệnh hỗ trợ** | RISC-V **RV32I** — đủ **37/37 lệnh** cơ sở (R, I, Load, Store, Branch, Jump, LUI, AUIPC) |
| **Vi kiến trúc** | Đường ống 5 tầng đồng bộ (`posedge clock`), 4 thanh ghi liên tầng, kiến trúc Harvard |
| **Xử lý xung đột** | 4 tuyến Forwarding (`EX→EX`, `WB→EX`, `WB→MEM`, `WB→ID`), Load-Use Stall 1 chu kỳ, Branch/Jump Flush 2 chu kỳ |
| **Mã nguồn RTL** | **14 tệp Verilog** tổng hợp được (`0` Latch, `0` Gated Clock, `0` lỗi Yosys check) |
| **Kiểm chứng tự động** | **21/21 bộ test PASS** (18 Directed + 3×500 Random = **1.646 lệnh**, 0 sai lệch Python Golden Model); **8/8 thuộc tính P1–P8**; **37/37 RV32I**; **6/6 SVA** (Verilator) |
| **FPGA đối chiếu** | Altera Cyclone II `EP2C35F672C6` (DE2): **3.159 / 33.216 LEs (10%)**, **1.464 D-FFs**, **Fmax = 70,58 MHz** (Slow 85°C, Setup `+5,831 ns`, Hold `+0,391 ns`) |
| **ASIC 45 nm Sign-off** | Nangate 45 nm (Yosys + OpenROAD + KLayout): khuôn **346,41 × 346,41 µm**, **15.363 cells**, **250 MHz (4,00 ns)**, Setup **`+0,18 ns`**, Hold **`+0,03 ns`**, WNS **`0,00 ns`**, **385.506 µm** dây, **130.933 vias**, **9,35 mW**, **0 lỗi DRC** |

---

## 2. Cơ sở lý thuyết RISC-V RV32I

### 2.1. Đặc trưng kiến trúc
- **Tập lệnh thu gọn (RISC):** Mọi lệnh có độ dài cố định **32-bit**, vị trí các trường thanh ghi nguồn (`rs1`, `rs2`) và đích (`rd`) luôn cố định giúp mạch giải mã đơn giản và nhanh.
- **Kiến trúc Load / Store:** Chỉ lệnh nạp (`LB/LH/LW/LBU/LHU`) và lưu (`SB/SH/SW`) mới truy cập bộ nhớ dữ liệu. Mọi phép tính số học/logic chỉ thực hiện giữa các thanh ghi.
- **Kiến trúc Harvard:** Tách rời bộ nhớ lệnh (`INST_MEM.v`) và bộ nhớ dữ liệu (`DATA_MEM.v`) để tầng `IF` có thể nạp lệnh cùng lúc tầng `MEM` đọc/ghi RAM mà không gây xung đột cấu trúc.
- **Tập thanh ghi 32 × 32-bit:** Gồm `x0` đến `x31`. Trong đó **`x0` được nối cứng bằng `0`** ở mức phần cứng (bỏ qua mọi lệnh ghi vào `x0`). Thiết kế vật lý chỉ tốn **31 thanh ghi** (`reg_memory [1:31]` trong `REG_FILE.v`).

### 2.2. 6 định dạng lệnh 32-bit và bộ sinh số tức thời (`IMM_GEN.v`)

| Định dạng | Bit `31:25` | Bit `24:20` | Bit `19:15` | Bit `14:12` | Bit `11:7` | Bit `6:0` | Nhóm lệnh tiêu biểu |
| :---: | :---: | :---: | :---: | :---: | :---: | :---: | :--- |
| **R-type** | `funct7` | `rs2` | `rs1` | `funct3` | `rd` | `opcode` | `ADD, SUB, AND, OR, XOR, SLL, SRL, SRA, SLT, SLTU` |
| **I-type** | `imm[11:0]` (`31:20`) | — | `rs1` | `funct3` | `rd` | `opcode` | `ADDI, SLTI, XORI, ORI, ANDI, SLLI/SRLI/SRAI, LB/LH/LW/LBU/LHU, JALR` |
| **S-type** | `imm[11:5]` | `rs2` | `rs1` | `funct3` | `imm[4:0]` | `opcode` | `SB, SH, SW` |
| **B-type** | `imm[12\|10:5]` | `rs2` | `rs1` | `funct3` | `imm[4:1\|11]` | `opcode` | `BEQ, BNE, BLT, BGE, BLTU, BGEU` |
| **U-type** | `imm[31:12]` (`31:12`) | — | — | — | `rd` | `opcode` | `LUI, AUIPC` |
| **J-type** | `imm[20\|10:1\|11\|19:12]` | — | — | — | `rd` | `opcode` | `JAL` |

Khối `IMM_GEN.v` trích đúng các bit hằng số trên và mở rộng dấu (`sign = instruction[31]`) thành giá trị 32-bit `imm_ext` (với **B-type** và **J-type** luôn nối bit 0 bằng `0` để căn biên địa chỉ chẵn).

---

## 3. Nguyên lý hoạt động đường ống 5 tầng (Pipeline)

Thay vì để 1 lệnh chạy trọn từ đầu đến cuối trong 1 chu kỳ rất dài, bộ xử lý chia quá trình thực thi thành **5 giai đoạn độc lập**, ngăn cách nhau bởi **4 thanh ghi liên tầng đồng bộ** (`posedge clock`):

```text
  [ IF ] ──► IF/ID ──► [ ID ] ──► ID/EX ──► [ EX ] ──► EX/MEM ──► [ MEM ] ──► MEM/WB ──► [ WB ]
```

| Tầng | Tên tiếng Anh | Chức năng chính trong dự án |
| :---: | :--- | :--- |
| **IF** | Instruction Fetch | `IFU_PIPELINE` đọc mã lệnh 32-bit từ `INST_MEM` tại địa chỉ `PC` (bit 0 cố định `0`), đồng thời tính `PC + 4` hoặc chọn `pc_target` khi rẽ nhánh/nhảy. |
| **ID** | Instruction Decode | `CONTROL` giải mã `opcode`, `funct3`, `funct7_b5`; `REG_FILE` đọc `rs1`, `rs2`; `IMM_GEN` sinh hằng số 32-bit; `HAZARD_DETECTION` kiểm tra xung đột. |
| **EX** | Execute | MUX chuyển tiếp chọn toán hạng mới nhất; `ALU` (11 phép toán, dùng chung 1 bộ cộng/trừ 33-bit & 1 bộ dịch phải 33-bit) tính kết quả; đánh giá 6 điều kiện nhánh và tính `target_sum = (JALR ? rs1_fwd : ex_pc) + ex_imm`. |
| **MEM** | Memory Access | `DATA_MEM` (256 byte, `64×32-bit`) thực hiện đọc tổ hợp (`LB/LH/LW/LBU/LHU`) hoặc ghi đồng bộ (`SB/SH/SW`) theo `funct3`. Hỗ trợ chuyển tiếp `WB → MEM` cho `mem_store_data`. |
| **WB** | Write Back | Chọn giữa `wb_read_data` (nếu lệnh `Load`) và `wb_alu_result` (ALU hoặc `PC+4` cho `JAL/JALR`) rồi ghi cập nhật vào `reg_memory[wb_rd]` (nếu `wb_regwrite = 1` và `wb_rd != 0`). |

Nhờ gối đầu lệnh, khi đường ống đầy có thể có tối đa **5 lệnh đang thực thi đồng thời** ở 5 tầng khác nhau. Chu kỳ xung nhịp tối thiểu được rút ngắn xuống chỉ bằng tầng dài nhất:

$$T_{clk} \ge \max(T_{IF},\ T_{ID},\ T_{EX},\ T_{MEM},\ T_{WB}) + T_{setup} + T_{clk\text{-}to\text{-}q}$$

---

## 4. Cơ chế tự động xử lý xung đột (Hazards)

### 4.1. Xung đột cấu trúc (Structural Hazard)
- **Giải pháp:** Kiến trúc Harvard tách biệt hoàn toàn `INST_MEM.v` (đọc lệnh ở tầng `IF`) và `DATA_MEM.v` (đọc/ghi dữ liệu ở tầng `MEM`).

### 4.2. Xung đột dữ liệu RAW & 4 tuyến chuyển tiếp dữ liệu (`FORWARDING_UNIT.v`)
Xảy ra khi lệnh sau cần đọc thanh ghi `rs1`/`rs2` mà lệnh trước vừa tính xong nhưng chưa kịp ghi vào `REG_FILE`. Dự án triển khai đủ **4 tuyến chuyển tiếp** mà không làm dừng CPU:

| Tuyến | Điều kiện kích hoạt | Hành vi phần cứng |
| :---: | :--- | :--- |
| **`EX/MEM → EX`** | `ex_mem_regwrite && ex_mem_rd != 0 && ex_mem_rd == id_ex_rs` | `forward_a/b = 2'b10` (ưu tiên cao nhất — lấy kết quả mới nhất từ `mem_alu_result`) |
| **`MEM/WB → EX`** | `mem_wb_regwrite && mem_wb_rd != 0 && mem_wb_rd == id_ex_rs` *(không trùng EX)* | `forward_a/b = 2'b01` (lấy `wb_write_data` đưa về đầu vào ALU) |
| **`WB → MEM`** | `mem_wb_regwrite && mem_wb_rd != 0 && mem_wb_rd == ex_mem_rs2` | `forward_mem_data = 1` (chuyển dữ liệu đọc từ `Load` thẳng sang đầu ghi của `Store` liền sau) |
| **`WB → ID`** | `wb_en && write_reg == read_reg_num` | Bypass nội bộ ngay trong `REG_FILE.v` khi đọc và ghi cùng thanh ghi trong cùng 1 chu kỳ |

### 4.3. Xung đột nạp-dùng (Load-Use Hazard) & `HAZARD_DETECTION.v`
Khi lệnh liền sau cần dữ liệu từ một lệnh `Load` đứng ngay trước, dữ liệu RAM chỉ sẵn sàng **sau tầng `MEM`**, nên không thể chuyển tiếp sớm sang tầng `EX`. Khối `HAZARD_DETECTION.v` kiểm tra:

```verilog
load_use = id_ex_memread & (|id_ex_rd) &
           ((uses_rs1 & (id_ex_rd == if_id_rs1)) |
            (uses_rs2 & (id_ex_rd == if_id_rs2)));
```

* Lưu ý thiết kế: `uses_rs1` và `uses_rs2` được lọc theo `if_id_opcode` để **không stall nhầm** các lệnh không dùng `rs1/rs2` như `LUI`, `AUIPC`, `JAL`.
* Khi `load_use = 1` (và không có rẽ nhánh): kích hoạt **`stall_pc = 1`** (giữ nguyên `PC`), **`stall_if_id = 1`** (giữ nguyên lệnh ở `IF/ID`) và **`flush_id_ex = 1`** (chèn 1 bong bóng `NOP` vào `ID/EX`). Đúng 1 chu kỳ sau, dữ liệu `Load` đã ở tầng `MEM/WB` và được chuyển tiếp thẳng vào ALU.

### 4.4. Xung đột điều khiển (Control Hazard)
Quyết định rẽ nhánh/nhảy (`ex_pc_src = (ex_branch & branch_cond) | ex_jump`) được xác định tại tầng `EX`. Khi nhánh xảy ra, 2 lệnh kế tiếp đã nạp sai vào `IF/ID` và `ID/EX`:
- `branch_taken_ex` luôn **ưu tiên cao hơn `stall`**.
- Kích hoạt đồng thời **`flush_if_id = 1`** và **`flush_id_ex = 1`**, xóa sạch 2 lệnh sai thành `NOP` (`32'h0000_0013`) và nạp địa chỉ đích `ex_pc_target` vào `PC`.

---

## 5. Minh họa từng bước: CPU tính ra 1 phép toán như thế nào?

### 5.1. Ví dụ 1 — Phép cộng có Forwarding: `add x3, x1, x2` (`5 + 3 = 8`)

Xét 3 lệnh đầu tiên trong chương trình kiểm thử gốc ([INST_MEM.v](rtl/mem/INST_MEM.v)):
```asm
PC = 0x00:  addi x1, x0, 5    # 32'h00500093  -> x1 = 5
PC = 0x04:  addi x2, x0, 3    # 32'h00300113  -> x2 = 3
PC = 0x08:  add  x3, x1, x2   # 32'h002081b3  -> x3 = x1 + x2 = 8
```

#### Bước A — Giải mã nhị phân của lệnh `add x3, x1, x2` (`32'h002081b3`)
```text
Bit:    31:25     24:20   19:15   14:12   11:7    6:0
Binary: 0000000   00010   00001   000     00011   0110011
Ý nghĩa: funct7   rs2=x2  rs1=x1  funct3  rd=x3   opcode (R-type)
```

#### Bước B — Dòng chảy gối đầu qua 5 tầng theo từng chu kỳ xung nhịp

| Chu kỳ | `IF` | `ID` | `EX` | `MEM` | `WB` |
| :---: | :--- | :--- | :--- | :--- | :--- |
| **1** | `addi x1, x0, 5` (`0x00`) | — | — | — | — |
| **2** | `addi x2, x0, 3` (`0x04`) | `addi x1, x0, 5` | — | — | — |
| **3** | **`add x3, x1, x2`** (`0x08`) | `addi x2, x0, 3` | `addi x1`: ALU tính `0 + 5 = 5` | — | — |
| **4** | `sub x4, x1, x2` (`0x0C`) | **`add x3, x1, x2`** *(đọc `x1=0, x2=0` cũ)* | `addi x2`: ALU tính `0 + 3 = 3` | `addi x1`: `mem_alu_result = 5` | — |
| **5** | `and x5, x1, x2` (`0x10`) | `sub x4, x1, x2` | **`add x3`**: `FwdA=01` (lấy `5` từ WB), `FwdB=10` (lấy `3` từ MEM) → **ALU = `5 + 3 = 8`** | `addi x2`: `mem_alu_result = 3` | **`addi x1`**: ghi **`x1 <= 5`** |
| **6** | `or x6, x1, x2` (`0x14`) | `and x5, x1, x2` | `sub x4`: `FwdA=00` (đã nhận `5` nhờ bypass `WB→ID`), `FwdB=01` (lấy `3` từ WB) → **ALU = `2`** | **`add x3`**: `mem_alu_result = 8` | **`addi x2`**: ghi **`x2 <= 3`** |
| **7** | `xor x7, x1, x2` (`0x18`) | `or x6, x1, x2` | `and x5`: ALU = `1` | `sub x4`: `mem_alu_result = 2` | **`add x3`**: ghi **`x3 <= 8`** |

Điểm mấu chốt ở **Chu kỳ 5**:
1. Trong `REG_FILE`, `x1` và `x2` chưa kịp cập nhật trước lúc `add x3` đi vào tầng `ID` (ở chu kỳ 4 chúng vẫn đang mang giá trị cũ `0`).
2. Nhưng ở tầng `EX` của chu kỳ 5, `FORWARDING_UNIT` phát hiện:
   - `wb_rd (x1) == ex_rs1 (x1)` → bật **`forward_a = 2'b01`** → lấy `wb_write_data = 5`.
   - `mem_rd (x2) == ex_rs2 (x2)` → bật **`forward_b = 2'b10`** → lấy `mem_alu_result = 3`.
3. `CONTROL` đã truyền xuống `alu_control = 4'b0010` (`ALU_ADD`) và `alusrc = 0` → `ALU` cộng **`5 + 3 = 8`**.
4. Kết quả `8` đi qua `EX/MEM` → `MEM/WB` và được ghi vào **`x3`** ở chu kỳ 7 mà **không mất bất kỳ chu kỳ chờ nào** (0 stall).

---

### 5.2. Ví dụ 2 — Xung đột nạp-dùng: `lw x10, 0(x0)` → `add x11, x10, x1` (`8 + 5 = 13`)

```asm
PC = 0x28:  lw   x10, 0(x0)     # đọc Mem[0x00] = 8 -> x10
PC = 0x2C:  add  x11, x10, x1   # cần x10 ngay sau lệnh lw -> Load-Use Stall 1 chu kỳ
```

| Chu kỳ | `IF` | `ID` | `EX` | `MEM` | `WB` |
| :---: | :--- | :--- | :--- | :--- | :--- |
| **T** | `add x11, x10, x1` | `lw x10, 0(x0)` | *(lệnh `sw`)* | ... | ... |
| **T+1** | **`add x11` *(bị giữ)*** | **`add x11` *(STALL!)*** | `lw x10`: tính địa chỉ `0 + 0 = 0` | ... | ... |
| **T+2** | `addi x12, x0, 0x123` | **`add x11, x10, x1`** *(đọc lại)* | **`NOP` *(bubble)*** | `lw x10`: đọc RAM **`= 8`** | ... |
| **T+3** | `sh x12, 4(x0)` | `addi x12` | **`add x11`**: **`FwdA=01` (lấy `8` từ WB)** → **ALU = `8 + 5 = 13`** | `NOP` | `lw x10`: ghi **`x10 <= 8`** |

- Ở chu kỳ **T+1**, `HAZARD_DETECTION` thấy `ex_memread = 1` và `ex_rd (x10) == id_rs1 (x10)` → bật `stall_pc = 1`, `stall_if_id = 1`, `flush_id_ex = 1`.
- Đúng 1 chu kỳ sau (**T+3**), giá trị `8` từ RAM đã tới tầng `MEM/WB` và được chuyển tiếp vào `ALU` để cộng với `x1 = 5`, ra kết quả **`x11 = 13`**.

---

### 5.3. Ví dụ 3 — Rẽ nhánh trong vòng lặp Fibonacci: `bne x16, x0, -16`

Tại `PC = 0x58`, lệnh `bne x16, x0, -16` (`32'hfe0818e3`):
1. `IMM_GEN` mở rộng dấu offset thành `ex_imm = -16` (`32'hFFFF_FFF0`).
2. Ở tầng `EX`, mạch so sánh nhanh `eq_fwd = ~(|(ex_fwd_a ^ ex_fwd_b))` kiểm tra `x16 != 0`.
3. Khi `x16 != 0` (`5` lần lặp đầu): `ex_pc_src = 1`, địa chỉ đích `ex_pc_target = 0x58 + (-16) = 0x48` (nhãn vòng lặp `LOOP`). Đồng thời `flush_if_id = 1` và `flush_id_ex = 1` xóa 2 lệnh nạp sai tại `0x5C` và `0x60`.
4. Ở lần kiểm tra cuối (`x16 == 0`): nhánh **không nhảy**, CPU chạy thẳng vào `0x5C` (`addi x18, x0, 100` → cờ hoàn tất `x18 = 100`) và dừng tại `0x60` (`beq x0, x0, 0`), kết quả **`Fib(6) = x17 = 8`**.

---

## 6. Tóm tắt chức năng 14 module RTL & Testbench

- **`rtl/core/PROCESSOR_PIPELINE.v`**: Module đỉnh kết nối `IFU_PIPELINE` (`PC`, `PC+4`, `INST_MEM`) với `DATAPATH_PIPELINE` và xuất các cổng debug.
- **`rtl/core/DATAPATH_PIPELINE.v`**: Lắp ghép đường dữ liệu 5 tầng, các MUX chuyển tiếp, so sánh nhánh, tính địa chỉ nhảy và MUX ghi ngược WB.
- **`rtl/mem/INST_MEM.v`**: ROM lệnh tổ hợp chứa sẵn 25 lệnh kiểm định RV32I (`PC[11:2]`, ngoài phạm vi trả về `NOP`).
- **`rtl/mem/DATA_MEM.v`**: RAM dữ liệu 256 byte (`64×32-bit`) hỗ trợ đọc/ghi Byte (`LB/LBU/SB`), Halfword (`LH/LHU/SH`), Word (`LW/SW`).
- **`rtl/stages/IF_ID_REG.v`**: Thanh ghi IF/ID chốt `PC` và mã lệnh, hỗ trợ `stall` và `flush` thành `NOP`.
- **`rtl/stages/ID_EX_REG.v`**: Thanh ghi ID/EX chốt điều khiển, toán hạng, `imm`, chỉ số thanh ghi; tách khối điều khiển/dữ liệu tối ưu D-FF.
- **`rtl/stages/EX_MEM_REG.v`**: Thanh ghi EX/MEM chốt kết quả EX, dữ liệu ghi RAM, cờ điều khiển, `rd` và `rs2`.
- **`rtl/stages/MEM_WB_REG.v`**: Thanh ghi MEM/WB chốt kết quả ALU, dữ liệu đọc RAM, `rd` và cờ ghi ngược WB.
- **`rtl/units/REG_FILE.v`**: Tập 31 thanh ghi 32-bit (`x0` nối cứng `0`), ghi đồng bộ `posedge clock`, đọc bất đồng bộ kèm bypass `WB → ID`.
- **`rtl/units/IMM_GEN.v`**: Giải mã và mở rộng dấu hằng số 32-bit cho 5 định dạng lệnh (`I, S, B, U, J`).
- **`rtl/units/CONTROL.v`**: Bộ điều khiển hợp nhất giải mã `opcode/funct3/funct7_b5` cho 37 lệnh RV32I.
- **`rtl/units/HAZARD_DETECTION.v`**: Phát hiện Load-Use (`stall` 1 chu kỳ, lọc `uses_rs1/rs2`) và ưu tiên `flush` khi rẽ nhánh/nhảy.
- **`rtl/units/ALU.v`**: Khối tính toán 32-bit thực hiện 11 phép toán (dùng chung 1 bộ cộng/trừ & 1 bộ dịch phải 33-bit), xuất cờ `zero`, `lt_signed`, `lt_unsigned`.
- **`rtl/units/FORWARDING_UNIT.v`**: Điều khiển chuyển tiếp dữ liệu `EX/MEM → EX`, `MEM/WB → EX` (`forward_a/b`) và `WB → MEM` (`forward_mem_data`).
- **`tb/PROCESSOR_PIPELINE_tb.v`**: Testbench tự kiểm tra tạo xung 100 MHz, xuất dạng sóng `.vcd`, in vết từng chu kỳ và đối chiếu 20 điều kiện thanh ghi/RAM.

---

## 7. Cấu trúc thư mục

```text
Risc_v_Pipeline/
├── rtl/                        # Mã nguồn RTL lõi (14 file Verilog tổng hợp được)
│   ├── core/                   # Module đỉnh & đường dữ liệu trung tâm
│   │   ├── PROCESSOR_PIPELINE.v
│   │   └── DATAPATH_PIPELINE.v
│   ├── stages/                 # 4 thanh ghi liên tầng đường ống (posedge clock)
│   │   ├── IF_ID_REG.v
│   │   ├── ID_EX_REG.v
│   │   ├── EX_MEM_REG.v
│   │   └── MEM_WB_REG.v
│   ├── units/                  # Các khối chức năng & xử lý xung đột
│   │   ├── ALU.v
│   │   ├── CONTROL.v
│   │   ├── IMM_GEN.v
│   │   ├── REG_FILE.v
│   │   ├── FORWARDING_UNIT.v
│   │   └── HAZARD_DETECTION.v
│   └── mem/                    # Bộ nhớ lệnh (ROM) & Bộ nhớ dữ liệu (RAM)
│       ├── INST_MEM.v
│       └── DATA_MEM.v
├── tb/                         # Mô phỏng chức năng & dạng sóng (Icarus / ModelSim)
│   ├── PROCESSOR_PIPELINE_tb.v
│   ├── pipeline_wave.gtkw
│   ├── run_sim.do
│   ├── run_gtkwave.bat
│   └── run_modelsim.bat
├── verification/               # Môi trường kiểm chứng tự kiểm tra (Golden + P1–P8 + SVA)
├── fpga/                       # Nhánh tổng hợp đối chiếu FPGA (Quartus II Cyclone II)
│   ├── DE2_TOP_RISC_V.v
│   ├── PROCESSOR_PIPELINE.qpf / .qsf / .sdc
│   └── output_files/
├── asic/                       # Nhánh Semi-Custom ASIC 45 nm (Yosys + OpenROAD + KLayout)
│   ├── constraints/
│   ├── scripts/
│   ├── reports/
│   ├── out/                    # GDSII, DEF, ODB, netlist & ảnh layout
│   ├── logs/
│   ├── run_nangate45_flow.sh
│   ├── open_openroad_gui.bat
│   └── open_klayout_gds.bat
├── docs/                       # Sơ đồ khối, ảnh dạng sóng & tài liệu hướng dẫn
│   └── diagrams/
└── .vscode/tasks.json          # Phím tắt chạy nhanh flow trong VS Code
```

---

## 8. Cách chạy nhanh

1. **Mô phỏng RTL + GTKWave:** Chạy `tb\run_gtkwave.bat` (hoặc `tb\run_modelsim.bat` cho ModelSim).
2. **Kiểm chứng tự động (Golden Model + P1–P8 + Verilator SVA):**
   ```powershell
   python verification\run_workflow.py
   ```
3. **Full OpenROAD RTL-to-GDSII Flow (45 nm Nangate45, WSL2 Ubuntu):**
   ```powershell
   wsl.exe -d Ubuntu --cd "D:\hoctap\ki 7\do_an_thiet_ke_1\Risc_v_Pipeline\asic" -- bash run_nangate45_flow.sh
   ```
4. **Mở Layout:** Chạy `asic\open_openroad_gui.bat` hoặc `asic\open_klayout_gds.bat`.
5. **Tổng hợp FPGA:** Mở `fpga\PROCESSOR_PIPELINE.qpf` bằng Altera Quartus II.
