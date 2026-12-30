# RISC-V Assembly Mini-Projects (IT3280E)

Course projects for **IT3280E – Assembly Language and Computer Architecture Lab** at **Hanoi University of Science and Technology (HUST)**, implemented in 32-bit RISC-V Assembly (`RV32IM` + User-Level Interrupts `N`) for the **RARS 1.6** simulator.

## Student Information

| Field | Details |
| :--- | :--- |
| **Student Name** | Đỗ Nguyễn Hải Dương |
| **Student ID** | `202516984` |
| **Class Code** | `171248` |
| **Course** | `IT3280E` – Assembly Language and Computer Architecture Lab |
| **Simulator / ISA** | [RARS v1.6](https://github.com/TheThirdOne/rars) (`RV32IM` + User-Level Trap Extension) |

---

## Repository Structure

```text
.
├── 202516984_s5.asm                # Topic 5: Interrupt-Driven Electronic Lock System
├── breakout.asm                    # Topic 19: Real-Time Breakout Arcade Game
├── report_bai5_electronic_lock.tex # Detailed LaTeX report for Topic 5
├── report_bai19_breakout.tex       # Detailed LaTeX report for Topic 19
└── README.md
```

---

## 1. Topic 5: Electronic Lock System (`202516984_s5.asm`)

An embedded digital lock interfacing with RARS **Digital Lab Sim** ($4 \times 4$ hexadecimal matrix keypad and dual 7-segment LED displays at `0xFFFF0010–0xFFFF0014`).

### Architectural Highlights
- **Interrupt-Driven Keypad I/O:** Uses RISC-V User-Level External Interrupts (`utvec`, `uie`, `ustatus`, `ucause`, `uret`) with an asynchronous RAM mailbox (`pending_key`) and `20 ms` sleep slices (`ecall 32`), eliminating continuous MMIO polling and Java Swing GUI lag in RARS.
- **Explicit-Length Variable PINs (`4 <= n <= 32`):** Stores raw digit arrays alongside 4-byte aligned length counters (`pass_len`, default `1234`) so passwords containing digit `0` (`0x00`) are never truncated like C-style strings.
- **IRQ-Muted 3-Second Auto-Relock:** Valid authentication displays `On`, disables keypad IRQ (`0x00` to `0xFFFF0012`) for `3000 ms` to ignore stray key presses, then automatically re-arms interrupts and returns to idle (`--`).
- **60-Second Hardware Brute-Force Lockout:** After `3` consecutive failed attempts (`MAX_FAIL = 3`), keypad interrupts are disabled at the peripheral level while an OS wall-clock loop (`ecall 30`) displays a live countdown (`60..00`) with delta-only LED refreshes.
- **Dual-Validated Two-Stage Password Change:** Requires verifying the active PIN (`C1`) before entering a new PIN (`C2`), rejecting candidates shorter than 4 digits or identical to the current PIN (`Er`), and zero-wiping trailing bytes `[pass_len..31]` in `.data`.

### Keypad Controls & 7-Segment Indicators

| Key / Indicator | Role / Meaning |
| :--- | :--- |
| `0` – `9` | Append digit to `input_buf` (max 32 digits); right LED echoes `-d` |
| `f` | Confirm / Submit PIN (unlock or password update stages) |
| `a` | Enter two-stage password modification mode (`C1` $\rightarrow$ `C2`) |
| `c` | Global Clear / Cancel: flushes input buffer and resets FSM to idle (`--`) |
| `--` | Idle state waiting for PIN input |
| `On` / `OF` | Authentication succeeded (3 s unlock pulse) / Authentication failed |
| `C1` / `C2` / `Er` | Enter old PIN / Enter new PIN / Invalid new PIN ($n < 4$ or unchanged) |
| `60` .. `00` | 1-minute security lockout countdown (keypad hardware muted) |

### Running in RARS 1.6
1. Open `202516984_s5.asm` in **RARS 1.6** and set the run-speed slider to **Max**.
2. Open **Tools $\rightarrow$ Digital Lab Sim** and click **Connect to Program**.
3. Press **F3** (*Assemble*) and **F5** (*Run*).
4. Interact directly with the $4 \times 4$ hexadecimal keypad in the *Digital Lab Sim* window (default password: `1 2 3 4 f`).

---

## 2. Topic 19: Breakout Arcade Game (`breakout.asm`)

A real-time arcade Breakout game running on RARS **Bitmap Display** and **Keyboard and Display MMIO Simulator** (`0xFFFF0000–0xFFFF0004`).

### Architectural Highlights
- **Direct `.data` Framebuffer Mapping:** Places `display_buf` (`64 x 32 x 4 = 8192` bytes) first in `.data` so logical pixel `(0, 0)` aligns directly with `0x10010000` while preserving natural 4-byte alignment for subsequent `.word` state variables at `0x10012000`.
- **5:1 Dual-Rate Game Loop:** Non-blocking MMIO polling (`KBD_CTRL` bit 0) runs every `15 ms` (`~66.7 Hz`) for instant paddle response, while `BALL_TICK_DIV = 5` advances ball physics every `75 ms` (`~13.3 cells/s`).
- **Split-Half Paddle Steering & Captive Launch:** Before launch (`ball_state = 0`), moving the paddle drags the docked ball along for pre-launch aiming. During play, catching the ball on the left or right half of the paddle actively steers horizontal velocity (`dx = -1` or `dx = +1`) with wall-corner reclamping.
- **Tunnel-Free 3-Neighbor Physics & $O(1)$ Brick Lookup:** Probes horizontal, vertical, and outer-diagonal neighbors independently to resolve face, seam, and corner rebounds accurately. Hit coordinates map directly to the 1D `bricks` array in $O(1)$ via RV32M integer division (`div`), fully parameterized by 6 `.eqv` constants (up to 256 bricks).
- **Selective Dirty-Region Rendering:** Clears the screen once at startup and repaints only changed cells per tick (`0–26` `sw` writes vs. `2048` full-frame writes), reducing VRAM store traffic by $>98.7\%$ and eliminating screen flicker.

### RARS Peripheral Configuration & Controls

| Setting / Key | Value / Action |
| :--- | :--- |
| **Bitmap Display – Unit Width / Height** | `8` px $\times$ `8` px |
| **Bitmap Display – Display Width / Height** | `512` px $\times$ `256` px ($64 \times 32$ logical grid) |
| **Bitmap Display – Base Address** | `0x10010000 (.data)` |
| `A` / `a` | Move paddle left by 2 cells (clamped at `x = 0`) |
| `D` / `d` | Move paddle right by 2 cells (clamped at `x = 52`) |
| `Space` | Launch docked ball vertically (`dx = 0, dy = -1`) from paddle center |

### Running in RARS 1.6
1. Open `breakout.asm` in **RARS 1.6** and set the run-speed slider to **Max**.
2. Open **Tools $\rightarrow$ Bitmap Display**, configure the dimensions and base address from the table above, and click **Connect to Program**.
3. Open **Tools $\rightarrow$ Keyboard and Display MMIO Simulator** and click **Connect to Program**.
4. Press **F3** (*Assemble*) and **F5** (*Run*), then click inside the lower **KEYBOARD** input box of the MMIO Simulator and use `A`, `D`, and `Space` to play.

---

## Compiling the LaTeX Reports

Both standalone reports (`report_bai5_electronic_lock.tex` and `report_bai19_breakout.tex`) compile cleanly with `pdflatex` (TeX Live / Overleaf):

```bash
pdflatex report_bai5_electronic_lock.tex
pdflatex report_bai19_breakout.tex
```

Place simulation screenshots inside a `figures/` directory matching the paths referenced by `\insertimg{figures/...}` (if screenshots are not yet uploaded, the reports still compile without errors using automatic placeholder frames).
