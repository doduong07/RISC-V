# RISC-V Assembly Projects

Collection of 32-bit RISC-V Assembly mini-projects (`RV32IM` + User-Level Interrupts `N`) built for the **RARS v1.6** simulator, bundled directly in this repository (`rars1_6.jar`).

---

## Repository Structure

```text
RISC-V/
├── Breakout_game/
│   └── breakout.asm                 # Real-Time Breakout Arcade Game (Bitmap Display + Keyboard MMIO)
├── Electronic_lock/
│   └── electronic_lock_main.asm     # Interrupt-Driven Electronic Lock System (Digital Lab Sim)
├── rars1_6.jar                      # RARS v1.6 Simulator (Java executable)
└── README.md
```

---

## Quick Start

**Prerequisites:** Java Runtime Environment (JRE / JDK 8+).

```bash
git clone https://github.com/doduong07/RISC-V.git
cd RISC-V
java -jar rars1_6.jar
```

*(On Windows/macOS, you can also double-click `rars1_6.jar` directly to launch RARS v1.6.)*

---

## 1. Electronic Lock System (`Electronic_lock/electronic_lock_main.asm`)

An interrupt-driven digital lock interfacing with RARS **Digital Lab Sim** ($4 \times 4$ hexadecimal matrix keypad and dual 7-segment LED displays at `0xFFFF0010–0xFFFF0014`).

### Key Features
- **Interrupt-Driven Keypad I/O:** Uses RISC-V User-Level External Interrupts (`utvec`, `uie`, `ustatus`, `ucause`, `uret`) paired with an asynchronous RAM mailbox (`pending_key`) and `20 ms` sleep slices (`ecall 32`), eliminating continuous MMIO polling and Java Swing GUI lag in RARS.
- **Variable-Length Password (`4 <= n <= 32`):** Stores raw digit bytes alongside an explicit length counter (`pass_len`, default PIN: `1234`) so passwords containing digit `0` (`0x00`) are never truncated like null-terminated strings.
- **60-Second Brute-Force Hardware Lockout:** Reaching `3` consecutive failed unlock attempts (`MAX_FAIL = 3`) disables keypad interrupts at the peripheral level (`0x00` written to `0xFFFF0012`) while an OS wall-clock loop (`ecall 30`) displays a live 60-second countdown (`60..00`) with delta-only LED refreshes.
- **Two-Stage Runtime Password Modification:** Pressing `a` verifies the current PIN first (`C1`) before accepting a new PIN (`C2`), enforcing minimum length `n >= 4` (`Er` on short entries) and zero-wiping trailing bytes `[pass_len..31]` in `.data`.

### Keypad Controls & 7-Segment Status Codes

| Key / Display | Description |
| :--- | :--- |
| `0` – `9` | Append digit to `input_buf` (up to 32 digits); right LED echoes `-d` |
| `f` | Confirm / Submit PIN (unlock or password change) |
| `a` | Enter two-stage password change mode (`C1` $\rightarrow$ `C2`) |
| `c` | Clear current input buffer / Cancel password change and return to `--` |
| `--` | Idle state waiting for keypad input |
| `On` / `OF` | Password matched (unlocked / saved) / Password mismatch |
| `C1` / `C2` / `Er` | Verify old PIN / Enter new PIN / Error: new PIN shorter than 4 digits |
| `60` .. `00` | 1-minute lockout countdown (all keypad inputs disabled in hardware) |

### How to Run
1. Launch `rars1_6.jar` and open `Electronic_lock/electronic_lock_main.asm`.
2. Set the execution speed slider to **Max**.
3. Open **Tools $\rightarrow$ Digital Lab Sim** and click **Connect to Program**.
4. Press **F3** (*Assemble*) and **F5** (*Run*), then click keys on the $4 \times 4$ hexadecimal keypad (default unlock sequence: `1` `2` `3` `4` `f`).

---

## 2. Breakout Arcade Game (`Breakout_game/breakout.asm`)

A real-time arcade Breakout game driving RARS **Bitmap Display** ($64 \times 32$ logical grid) and **Keyboard and Display MMIO Simulator** (`0xFFFF0000–0xFFFF0004`).

### Key Features
- **Direct `.data` Framebuffer Mapping:** Places `display_buf` (`64 x 32 x 4 = 8192` bytes) at the start of `.data` so logical cell `(0, 0)` maps directly to `0x10010000` while maintaining natural 4-byte alignment for subsequent `.word` state variables.
- **5:1 Dual-Rate Game Loop:** Non-blocking MMIO polling (`KBD_CTRL` bit 0) runs every `15 ms` (`~66.7 Hz`) for responsive paddle control, while `BALL_TICK_DIV = 5` updates ball movement every `75 ms` (`~13.3 cells/s`).
- **Split-Half Paddle Steering & Captive Launch:** Shifting the paddle before launch (`ball_state = 0`) drags the docked ball along for aiming. Catching the falling ball on the left or right half of the paddle actively steers horizontal velocity (`dx = -1` or `dx = +1`) with corner wall reclamping.
- **3-Neighbor Collision Probing & $O(1)$ Brick Hashing:** Probes horizontal, vertical, and outer-diagonal neighbors independently to handle face, seam, and corner bounces without tunneling. Hit coordinates map directly to the 1D `bricks` array in $O(1)$ via integer division (`div`), configurable up to 256 bricks through 6 `.eqv` constants.
- **Selective Dirty-Region Rendering:** Clears VRAM once at startup and updates only modified cells per frame (`0–26` `sw` writes instead of `2048` full-screen writes), reducing framebuffer traffic by $>98.7\%$ and preventing screen flicker.

### Peripheral Settings & Controls

| Setting / Key | Configuration / Action |
| :--- | :--- |
| **Bitmap Display – Unit Width / Height** | `8` $\times$ `8` |
| **Bitmap Display – Display Width / Height** | `512` $\times$ `256` ($64 \times 32$ logical cells) |
| **Bitmap Display – Base Address** | `0x10010000 (.data)` |
| `A` / `a` | Move paddle left by 2 cells (clamped at `x = 0`) |
| `D` / `d` | Move paddle right by 2 cells (clamped at `x = 52`) |
| `Space` | Launch docked ball vertically (`dx = 0, dy = -1`) from paddle center |

### How to Run
1. Launch `rars1_6.jar` and open `Breakout_game/breakout.asm`.
2. Set the execution speed slider to **Max**.
3. Open **Tools $\rightarrow$ Bitmap Display**, set the dimensions and base address from the table above, and click **Connect to Program**.
4. Open **Tools $\rightarrow$ Keyboard and Display MMIO Simulator** and click **Connect to Program**.
5. Press **F3** (*Assemble*) and **F5** (*Run*), click inside the lower **KEYBOARD** input box of the MMIO Simulator, and use `A`, `D`, and `Space` to play.
