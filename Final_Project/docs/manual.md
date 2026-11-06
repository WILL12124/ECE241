# Graph War — Project Design Manual

ECE241 Final Project · Team: **Tony Zuo** (display & input) · **William Li** (math & game logic)
Version 0.1 · Nov 6, 2026 · Status: design frozen for M1, open items listed in §11

> This manual is the team's internal design spec. It defines **what** each module does and **how modules talk to each other** (ports, encodings, timing, FSM states, test cases), so the two of us can build in parallel and integrate without surprises. It intentionally does **not** contain finished Verilog: per the course AI policy, all code must be written and explained by us. See §12.

---

## Contents
1. [Game overview](#1-game-overview)
2. [Design decisions](#2-design-decisions)
3. [System architecture](#3-system-architecture)
4. [Global conventions & encodings](#4-global-conventions--encodings)
5. [The curve math](#5-the-curve-math)
6. [Module specifications](#6-module-specifications)
7. [Top-level pin map](#7-top-level-pin-map)
8. [Schedule, milestones & division of work](#8-schedule-milestones--division-of-work)
9. [Verification plan](#9-verification-plan)
10. [Extension plan (cubic, sine)](#10-extension-plan-cubic-sine)
11. [Risks & open items](#11-risks--open-items)
12. [Citations & AI policy](#12-citations--ai-policy)
- [Appendix A: PS/2 scan codes](#appendix-a-ps2-scan-codes-set-2)
- [Appendix B: Python golden model](#appendix-b-python-golden-model)

---

## 1. Game overview

Two players stand on opposite sides of a 320×240 screen with fixed obstacles in between. Players take turns. On your turn you type two coefficients `a` and `b`, press **Enter**, and the FPGA draws the graph of

```
y(t) = a'·t² + b'·t        (a', b' are a, b after fixed scaling, see §5)
```

starting at your position and moving toward the opponent one column at a time (`t` = columns travelled). The shot:

- **hits** if the curve touches the opponent's 9×9 box → shooter scores 1, both players get new random heights;
- **misses** if it hits an obstacle or leaves the screen.

The curve stays on screen for 1 s, then the turn passes to the other player. **First to 3 hits wins.**

### Controls

| Input | Action |
|---|---|
| `0`–`9` | Append a digit to the selected coefficient (max magnitude 999) |
| `-` | Toggle the sign of the selected coefficient |
| `Backspace` | Clear the selected coefficient to 0 |
| `Tab` | Switch selected coefficient (`a` ↔ `b`) |
| `Enter` | Fire |
| `KEY0` | Reset the whole game |
| `SW9` = 1 | **Debug input mode** (no keyboard needed, see §6.7) |

Each player keeps their own `a`, `b` between turns, so you can adjust your last shot instead of re-typing it.

### What the player sees

- **VGA**: black background; P1 = blue box (left), P2 = red box (right); grey obstacles; P1's curve in cyan, P2's in yellow. On game over, the screen fills with the winner's colour.
- **HEX5 / HEX4**: P1 score / P2 score.
- **HEX3..HEX0**: the selected coefficient of the current player, sign and 3 decimal digits (e.g. `- 1 2 5`).
- **LEDR**: whose turn it is, which coefficient is selected, hit flash (§6.9).

---

## 2. Design decisions

| # | Decision | Choice | Why |
|---|---|---|---|
| D1 | Function form | `y = a'·t² + b'·t` now; datapath built for `+ c'·t³` | Forward differences need adders only. A third difference register costs almost nothing and keeps the cubic stretch goal a small change (§10) |
| D2 | Evaluator interface | Evaluator and curve walker are **separate modules** joined by an `init/step/y_int` contract | A future `func_eval_sin` can drop in without touching the walker (§10) |
| D3 | Resolution | **320×240, 9-bit colour** (3 bits per channel) | Finer curves; frame buffer = 76,800 × 9 = 691 Kbit, about 17% of on-chip M10K |
| D4 | Coefficient range | Signed decimal **−999…+999** (11-bit two's complement) | 3 digits give fine enough aiming (about 1–2 px at the far side per unit step, §5.3) |
| D5 | Fixed point | 40-bit signed, **24 fractional bits** (Q15.24) | One format for t², t and (future) t³ terms; no overflow while the curve is on screen |
| D6 | Obstacles | 3 fixed rectangles, combinational `obstacle_map` | Simple and deterministic to test; a ROM map is a stretch goal |
| D7 | Win rule | First to 3 hits; positions re-randomised after each hit (LFSR) | Short games for the demo |
| D8 | Info display | HEX + LEDR only (no text on VGA) | Removes a font ROM from the critical path. **This changes the proposal's week-12 item "coefficients drawn on VGA"**: Tony's week 12 is replaced by the win-screen fill plus BCD display (§8) |
| D9 | Gaps in steep curves | Walker fills vertically between consecutive points and collision-checks every filled pixel | Without it a steep curve can jump over an obstacle or the target. Point-only plotting is fine for M1 |
| D10 | Fallback input | Debug mode: coefficients from `SW[7:0]`, fire with `KEY3` | Lets M1 work before the keyboard, and saves the demo if the keyboard fails |

---

## 3. System architecture

```mermaid
flowchart LR
    KB["PS/2 keyboard"] --> PS2["PS2_Controller<br/>(course IP)"]
    PS2 -->|byte, byte_en| DEC["ps2_decoder<br/>(Tony)"]
    DEC -->|key_code, key_ev| CE["coef_entry<br/>(Tony)"]
    SWK["SW, KEY"] --> CE
    CE -->|fire| GC["game_ctrl FSM<br/>(Will)"]
    CE -->|a, b, c| FE["func_eval_poly<br/>(Will)"]
    GC -->|start_shot, dir| CW["curve_walker<br/>(Will)"]
    CW -->|eval_init, eval_step| FE
    FE -->|y_int| CW
    RD["rate_div (Will)"] -->|tick| CW
    PG["position_gen<br/>LFSR (Will)"] -->|p1y, p2y| CW
    PG -->|p1y, p2y| SD
    GC -->|start_draw, mode| SD["scene_drawer<br/>(Tony)"]
    OM["obstacle_map (Will)"] -.->|wall| CW
    OM -.->|wall| SD
    SD -->|x, y, colour, plot| MX["pixel_mux<br/>(Tony)"]
    CW -->|x, y, plot| MX
    GC -->|mux_sel, player| MX
    MX --> VGA["vga_adapter<br/>(course IP)"] --> MON["VGA monitor"]
    GC -->|scores, player, flags| ST["status_display<br/>(Tony)"]
    CE -->|selected coef, field| ST
    ST --> HEX["HEX5..0, LEDR"]
```

**Data flow of one turn:** `game_ctrl` asks `scene_drawer` to repaint the scene (this erases the old curve) → enables `coef_entry` → on `fire`, starts `curve_walker` → the walker steps `func_eval_poly` once per `tick`, converts to screen y, fills and collision-checks pixels and sends them to the VGA through `pixel_mux` → reports `done` + `result` → `game_ctrl` updates scores and passes the turn.

**Only one writer drives the VGA at a time.** `game_ctrl` owns `mux_sel`, and the scene drawer and the walker never run together.

---

## 4. Global conventions & encodings

### 4.1 Clock, reset, handshakes
- One clock: `CLOCK_50` (50 MHz). Every register updates on `posedge clk`. No other clocks, no gated clocks.
- Reset: `resetn` = `KEY[0]` passed through a **2-flop synchroniser** in the top level; **synchronous, active-low** in every module.
- **Pulse** = high for exactly 1 cycle (`start_*`, `done`, `fire`, `tick`, `key_ev`, `eval_init`, `eval_step`).
- Handshake: the master pulses `start`; the slave runs and later pulses `done`. Result outputs stay valid from `done` until the next `start`.
- Pushbuttons (`KEY1..3`) are active-low. Each one is synchronised, then edge-detected into a 1-cycle press pulse.

### 4.2 Screen coordinates
| Signal | Width | Range | Notes |
|---|---|---|---|
| `x` | `[8:0]` | 0…319 | origin top-left |
| `y` | `[7:0]` | 0…239 | **screen y grows downward**; math y grows upward |
| internal signed x/y | `[10:0]` signed | −1024…1023 | used where out-of-range must be detected |

### 4.3 Colours — `colour[8:0] = {R[2:0], G[2:0], B[2:0]}`
| Name | Value | Use |
|---|---|---|
| `C_BG` | `9'b000_000_000` | background |
| `C_P1` | `9'b000_000_111` | P1 box (blue) |
| `C_P2` | `9'b111_000_000` | P2 box (red) |
| `C_OBS` | `9'b100_100_100` | obstacles (grey) |
| `C_CURVE1` | `9'b000_111_111` | P1 curve (cyan) |
| `C_CURVE2` | `9'b111_111_000` | P2 curve (yellow) |

Put these, plus the geometry constants below, in a shared `params.vh` and `` `include `` it everywhere. Never hard-code them in two places.

### 4.4 Geometry
| Constant | Value |
|---|---|
| `P1X` / `P2X` | 16 / 303 (box centres) |
| Player box | 9×9, centre ± 4 (`PR = 4`) |
| Player y range | 50…177 (`50 + lfsr[6:0]`) |
| Hit test | `|px − tx| ≤ 4 && |py − ty| ≤ 4` |

### 4.5 Obstacles (half-open ranges `[x0, x1) × [y0, y1)`)
| # | x | y |
|---|---|---|
| O1 | 100…139 | 120…199 |
| O2 | 180…209 | 40…99 |
| O3 | 230…259 | 150…239 |

Players (x 12…20 and 299…307) never overlap an obstacle, so random heights are always legal.

### 4.6 Coefficients
- Storage: sign + magnitude (`neg`, `mag[9:0]`, 0…999) inside `coef_entry`. Exported as 11-bit two's complement `a`, `b`, `c`.
- `c` is wired through everywhere but **held at 0** until the cubic extension (§10).

---

## 5. The curve math

### 5.1 Scaling (coefficient → per-column units, Q15.24)
| Term | Real value | Register value (×2²⁴) | Meaning |
|---|---|---|---|
| `A` | `a · 2⁻¹⁶` px/col² | `a <<< 8` | `a = −100` → gentle downward-opening arc (screen) |
| `B` | `b · 2⁻⁷` px/col | `b <<< 17` | `b = 128` → slope 1 (45°); max ≈ 7.8 |
| `C` | `c · 2⁻²⁴` px/col³ | `c` | reserved (cubic) |

`<<<` on a sign-extended 40-bit value. Sign-extend the 11-bit coefficient to 40 bits **before** shifting.

### 5.2 Forward differences (no multipliers)
For `y(t) = C t³ + A t² + B t`, with `y(0) = 0`:

| Register | Initial value (`eval_init`) | Update on each `eval_step` |
|---|---|---|
| `Y` | 0 | `Y ← Y + D1` |
| `D1` | `C + A + B` | `D1 ← D1 + D2` |
| `D2` | `6C + 2A` | `D2 ← D2 + D3` |
| `D3` | `6C` | constant |

All three updates happen **in the same clock edge** using the *old* values (non-blocking assignments). After `k` steps, `Y = y(k)` exactly (in fixed point). With `C = 0` this reduces to the quadratic case (`D3 = 0`). `6C = (C<<2) + (C<<1)`.

Integer part: `y_int = Y >>> 24` (arithmetic shift = floor). Screen row: `ny = y0 − y_int`.

### 5.3 Why these scales
- At the far side (`t ≈ 287`), changing `a` by 1 moves the endpoint ≈ 1.3 px and changing `b` by 1 moves it ≈ 2.2 px. The target box is 9 px, so aiming is fine-grained but not tedious.
- Y never overflows: the walker stops once `|y_int| > 240`, so `|Y| < 2³³`, well inside 40 bits.
- Example hits for tuning are in Appendix B.

---

## 6. Module specifications

Owner in brackets. "Comb." = purely combinational.

### 6.1 `func_eval_poly` [Will]
Evaluates the polynomial one column per `eval_step`.

| Port | Dir | Width | Description |
|---|---|---|---|
| `clk`, `resetn` | in | 1 | |
| `eval_init` | in | 1 | pulse: load initial differences from `a, b, c` |
| `eval_step` | in | 1 | pulse: advance `t` by 1 |
| `a`, `b`, `c` | in | 11 signed | coefficients; must be stable from `eval_init` to the end of the shot |
| `y_int` | out | 16 signed | `Y >>> 24`; valid **the cycle after** `eval_init`/`eval_step` |

Behaviour: §5.2. Nothing else. No knowledge of the screen.
**Contract (shared with any future evaluator):** `y_int = 0` after `eval_init`; after the n-th `eval_step`, `y_int = floor(f(n))` one cycle later.

### 6.2 `curve_walker` [Will]
Moves column by column, converts to screen space, fills gaps, checks collisions and emits pixels.

| Port | Dir | Width | Description |
|---|---|---|---|
| `clk`, `resetn` | in | 1 | |
| `start` | in | 1 | pulse from `game_ctrl` |
| `tick` | in | 1 | from `rate_div`: one column per tick |
| `dir` | in | 1 | 0 = move right (P1), 1 = move left (P2) |
| `x0`, `y0` | in | 9, 8 | shooter centre |
| `tx`, `ty` | in | 9, 8 | target centre |
| `eval_init`, `eval_step` | out | 1 | to evaluator |
| `y_int` | in | 16 signed | from evaluator |
| `px`, `py` | out | 9, 8 | pixel to draw |
| `plot` | out | 1 | draw `(px, py)` this cycle |
| `done` | out | 1 | pulse at end of shot |
| `result` | out | 2 | `2'b00` off-screen, `2'b01` wall, `2'b10` hit; valid from `done` |

Internal: `sx` (11-bit signed column), `cy` (last drawn row, signed), `ny` (target row this column), `fy` (row being filled), `step` (±1). Instantiates its own `obstacle_map`.

| State | Action | Next |
|---|---|---|
| `IDLE` | wait | `start` → `INIT` |
| `INIT` | `eval_init=1`; `sx←x0`; `cy←y0` | `WAIT_TICK` |
| `WAIT_TICK` | on `tick`: `eval_step=1`; `sx←sx±1` | `CALC` |
| `CALC` | `ny = y0 − y_int`; if `sx` outside 0…319 → result=off-screen; else `fy ← (ny==cy) ? cy : cy+step` (`step = sign(ny−cy)`) | `DONE` or `FILL` |
| `FILL` | check pixel `(sx, fy)` **in this order**: off-screen → `DONE`; wall → `DONE`; hit → `DONE`; else `plot=1`. If `fy==ny`: `cy←ny` → `WAIT_TICK`, else `fy←fy+step` (stay) | |
| `DONE` | `done=1` | `IDLE` |

Notes:
- `CALC` exists because `y_int` is registered and is valid one cycle after `eval_step`.
- One `FILL` pixel per clock. Even a 240-px jump takes 240 cycles (4.8 µs), much less than a tick.
- **M1 simplification allowed:** skip filling (check and plot only `(sx, ny)`). Add `FILL` in M2.
- The first column is `x0 ± 1`, so the curve never "hits" its own shooter.

### 6.3 `obstacle_map` [Will] — comb.
| Port | Dir | Width | Description |
|---|---|---|---|
| `x`, `y` | in | 9, 8 | |
| `wall` | out | 1 | 1 if `(x, y)` is inside O1, O2 or O3 (§4.5) |

Two instances: one in `scene_drawer`, one in `curve_walker`.

### 6.4 `rate_div` [Will]
Parameter `N` (default 250,000 → 200 columns/s, about 1.5 s to cross the screen). Output `tick` pulses every `N` cycles. Use `N = 4` in simulation.

### 6.5 `position_gen` [Will]
- 16-bit Fibonacci LFSR (taps 16, 14, 13, 11; seed `16'hACE1`), running **every cycle**, so the human-dependent timing of `pos_load` gives randomness.
- On `pos_load` pulse: `p1y ← 50 + lfsr[6:0]`, `p2y ← 50 + lfsr[14:8]`.
- On reset: `p1y = p2y = 120`.
- Outputs `p1y`, `p2y` (8-bit). `P1X`/`P2X` are constants from `params.vh`.

### 6.6 `ps2_decoder` [Tony]
Turns the raw byte stream from `PS2_Controller` into clean **key-press events**.

| Port | Dir | Width | Description |
|---|---|---|---|
| `byte`, `byte_en` | in | 8, 1 | from `PS2_Controller` (`received_data`, `received_data_en`) |
| `key_code` | out | 8 | make code of the key pressed |
| `key_ext` | out | 1 | 1 if it was preceded by `E0` |
| `key_ev` | out | 1 | pulse: a **new** press happened |

| State | On byte | Action / next |
|---|---|---|
| `NORMAL` | `E0` | `ext←1` → `NORMAL` |
| | `F0` | → `BREAK` |
| | other `k` | if `k == held`: ignore (auto-repeat); else `key_ev=1`, `held←k`; `ext←0` |
| `BREAK` | `k` | if `k == held`: `held←0`; `ext←0` → `NORMAL` |

Auto-repeat filter: a held key sends its make code repeatedly, and only the first one produces `key_ev`.

### 6.7 `coef_entry` [Tony]
Holds **per-player** coefficients and implements editing.

| Port | Dir | Width | Description |
|---|---|---|---|
| `key_code`, `key_ext`, `key_ev` | in | | from `ps2_decoder` |
| `enable` | in | 1 | from `game_ctrl` (high only in `S_INPUT`) |
| `player` | in | 1 | whose coefficients to edit and output |
| `SW[9:0]`, `key1_p`, `key2_p`, `key3_p` | in | | debug mode (see below), button press pulses |
| `a`, `b`, `c` | out | 11 signed | active player's coefficients (`c = 0` for now) |
| `field` | out | 2 | selected field: 0 = a, 1 = b (2 = c, reserved) |
| `sel_neg`, `sel_mag` | out | 1, 10 | selected field, for `status_display` |
| `fire` | out | 1 | pulse |

Registers: `{neg, mag}` × {a, b} × {P1, P2} (4 sets), `field`.

Keyboard editing (only when `enable && key_ev`):

| Key | Effect on selected field of current player |
|---|---|
| digit `d` | `m = mag·10 + d` (`mag·10 = (mag<<3)+(mag<<1)`); store only if `m ≤ 999` |
| `-` | `neg ← ~neg` |
| Backspace | `mag ← 0`, `neg ← 0` |
| Tab | `field ← field ^ 1` |
| Enter | `fire = 1` |

**Debug mode (`SW9 = 1`):** keyboard ignored. `KEY1` → `a ← 4 · sign-extend(SW[7:0])`, `KEY2` → `b ← 4 · sign-extend(SW[7:0])`, `KEY3` → `fire`. The range is −512…508 in steps of 4, enough to reach most hitting shots (App. B). ×4 is just `<<< 2`.

`field` resets to `a` on the rising edge of `enable` (the start of every turn).

### 6.8 `scene_drawer` [Tony]
Repaints the whole screen by raster scan: 76,800 pixels, one per cycle (≈1.54 ms).

| Port | Dir | Width | Description |
|---|---|---|---|
| `start` | in | 1 | pulse |
| `mode` | in | 2 | 0 = normal scene, 1 = fill `C_P1` (P1 wins), 2 = fill `C_P2` (P2 wins) |
| `p1y`, `p2y` | in | 8 | |
| `x`, `y`, `colour`, `plot` | out | 9, 8, 9, 1 | `plot = busy` |
| `done` | out | 1 | pulse after the last pixel |

Colour priority (comb. from the current `x, y`): P1 box → P2 box → obstacle → background.
Counter: `x` 0…319, wrap → `y+1`; finish after `(319, 239)`.

### 6.9 `status_display` [Tony] — comb. + small regs
| Output | Content |
|---|---|
| `HEX5` | P1 score (0–3) |
| `HEX4` | P2 score (0–3) |
| `HEX3` | `-` if `sel_neg`, else blank |
| `HEX2..0` | `sel_mag` in decimal via **binary→BCD (double dabble)**, 10-bit → 3 digits |
| `LEDR9` / `LEDR8` | P1's / P2's turn |
| `LEDR1..0` | selected field one-hot (`01` = a, `10` = b) |
| `LEDR7` | on for the 1 s show period if the last shot hit |
| game over | `HEX3..0` show `P  1` / `P  2`; all `LEDR` blink at 2 Hz |

### 6.10 `pixel_mux` [Tony] — comb.
`mux_sel = 0` → pass `scene_drawer` outputs. `mux_sel = 1` → pass the walker's `px, py, plot` with colour `player ? C_CURVE2 : C_CURVE1`.

### 6.11 `game_ctrl` [Will]
| State | Outputs / action | Next |
|---|---|---|
| `S_NEW_ROUND` | `pos_load=1` | `S_DRAW` |
| `S_DRAW` | `start_draw=1`, `mode=0`, `mux_sel=0` | `S_WAIT_DRAW` |
| `S_WAIT_DRAW` | | `draw_done` → `S_INPUT` |
| `S_INPUT` | `input_en=1` | `fire` → `S_SHOOT` |
| `S_SHOOT` | `start_shot=1`, `mux_sel=1` | `S_WAIT_SHOT` |
| `S_WAIT_SHOT` | on `shot_done`: latch `last_hit = (result==hit)`; if hit, `score[player]++` | `S_SHOW` |
| `S_SHOW` | wait 1 s (50,000,000 cycles; parameter) | hit & score = 3 → `S_OVER_DRAW`; hit → toggle player, `S_NEW_ROUND`; miss → toggle player, `S_DRAW` |
| `S_OVER_DRAW` | `start_draw=1`, `mode = 1 + winner`, `mux_sel=0` | `S_OVER` |
| `S_OVER` | `game_over=1` | stays until reset |

Reset → `S_NEW_ROUND`, `player = P1`, scores 0.
Outputs: `player`, `score1`, `score2`, `mux_sel`, `mode`, `input_en`, `start_draw`, `start_shot`, `pos_load`, `last_hit`, `game_over`.
`dir = player`; walker `x0/y0 = player ? (P2X, p2y) : (P1X, p1y)`; `tx/ty` = the other one.

---

## 7. Top-level pin map

`graph_war_top` instantiates everything above plus `vga_adapter` and `PS2_Controller`. Use the DE1-SoC pin assignment file (`DE1_SoC.qsf`) from the labs.

| Pin | Use |
|---|---|
| `CLOCK_50` | system clock |
| `KEY[0]` | reset (active-low) |
| `KEY[1..3]` | debug: load a / load b / fire |
| `SW[9]` | debug-mode enable; `SW[7:0]` debug value |
| `PS2_CLK`, `PS2_DAT` | keyboard (inout) |
| `HEX5..HEX0`, `LEDR[9:0]` | §6.9 |
| `VGA_R/G/B[7:0]`, `VGA_HS`, `VGA_VS`, `VGA_BLANK_N`, `VGA_SYNC_N`, `VGA_CLK` | `vga_adapter` |

`vga_adapter` parameters: `RESOLUTION = "320x240"`, `MONOCHROME = "FALSE"`, `BITS_PER_COLOUR_CHANNEL = 3`, `BACKGROUND_IMAGE` = a black 320×240 `.mif`. **Verify the names against the 2026 adapter documentation (§11).**

---

## 8. Schedule, milestones & division of work

Week numbers follow the course calendar (week 8 = week of Nov 2). Milestone PDFs are due on Quercus **before** our lab period and must include each person's work, the demo code with explanations and **ModelSim waveforms**.

| Week | Tony Zuo — display & input | William Li — math & game logic |
|---|---|---|
| **8** (Nov 2) | Run the VGA demo in DESim at 320×240; confirm adapter ports/params; create `params.vh` | Run the PS/2 demo; Python golden model (App. B) |
| **9** (Nov 9) | `scene_drawer` + `pixel_mux` + testbench; scene on board | `func_eval_poly` + `curve_walker` (no fill) + `obstacle_map` + `rate_div` + testbenches |
| **10 — M1** (Nov 16) | **Board:** scene drawn; integrate the walker so P1's curve animates from **debug-mode SW coefficients** and stops at obstacles or the edge. **Sim:** `scene_drawer`, `ps2_decoder` started | **Sim:** evaluator vs. golden model; walker off-screen, wall and hit cases; `obstacle_map` |
| **11 — M2** (Nov 23) | `ps2_decoder` + `coef_entry` (keyboard + debug), `status_display` with BCD. **Board:** typing shows on HEX. **Sim:** decoder (make/break/E0/repeat), coef editing, BCD | `game_ctrl`, `position_gen`, P2 fires left, `FILL` gap filling, scoring. **Board:** full two-player loop. **Sim:** `game_ctrl` full turn, walker fill |
| **12 — Final** (Nov 30) | Win-screen fill modes, LEDR effects, slides, photos | Integration, debugging, tuning `N` and scaling; backup video |
| stretch | — | cubic `c` field (§10), then sine evaluator |

Integration is **build-up**: every week's board demo is the previous one plus new modules. Keep a git tag per milestone (`m1`, `m2`) as a fallback.

**Work balance check (≥ 1.5 labs each):** Tony: scene raster + mux + PS/2 decoder FSM + coefficient editor + BCD/HEX display. Will: fixed-point evaluator + walker FSM with fill and collision + game FSM + LFSR/rate divider. Both: top level and integration.

---

## 9. Verification plan

Each module gets its own testbench (`tb_<module>.v`) in ModelSim. Run long-timer modules with small parameters (`rate_div N=4`, `SHOW_CYCLES=10`).

| Module | Test cases (must pass) |
|---|---|
| `func_eval_poly` | `a=b=0` → `y_int` stays 0; `b=128, a=0` → `y_int = t`; `a=−100, b=300`, 300 steps → matches golden model at every `t`; negative coefficients; reset mid-run |
| `curve_walker` | horizontal shot from (16,150) → `wall` at column 100 after 83 pixels; steep shot → `off-screen` top; known hitting pair (App. B) → `hit`; `dir=1` mirror case; with fill: no vertical gap > 1 px between consecutive plotted pixels |
| `obstacle_map` | corners and edges of each rectangle (inside / one pixel outside) |
| `scene_drawer` | exactly 76,800 `plot` cycles; `done` once; colour correct at box and obstacle edges; modes 1/2 give a solid fill |
| `ps2_decoder` | `1C` → event; `1C 1C 1C` → one event; `F0 1C` → none, then `1C` → event; `E0 75` → `ext=1` |
| `coef_entry` | type `1 2 5` → 125; `9 9 9 9` → stays 999; `-` toggles; Backspace → 0; Tab switches; P1/P2 values independent; `enable=0` ignores keys; debug mode loads `SW` |
| `status_display` | BCD of 0, 9, 10, 99, 100, 999; sign blank/minus |
| `game_ctrl` | miss → player toggles, scene redrawn; hit → score++, `pos_load`; third hit → `S_OVER_DRAW` with the correct winner mode |

Board/DESim checks: the VGA scene and curve in DESim first (Windows); keyboard on the real board only.

---

## 10. Extension plan (cubic, sine)

### Cubic term (small change)
1. `coef_entry`: add a `{neg, mag}` pair for `c` per player; `Tab` cycles `a → b → c → a`; `LEDR2` shows `c` is selected.
2. Stop forcing `c = 0`. `func_eval_poly` already implements `D2`/`D3` (§5.2).
3. Tune the scale (`c · 2⁻²⁴`: `c = 1` gives ≈ 1.6 px at `t = 300`).

### Sine (separate evaluator, same contract)
- `func_eval_sin`: `y = amp · sin(θ)`, `θ ← θ + ω` per step (phase accumulator), 256-entry sine ROM (`.mif`, Q1.15) × `amp` (one DSP multiplier), output `y_int` with the same timing contract as §6.1.
- Add `ftype` (polynomial / sine) to `coef_entry` (e.g. the `F` key) and a 2:1 mux on `y_int` in the top level. **The walker does not change.**

---

## 11. Risks & open items

| Risk / open item | Mitigation | Owner |
|---|---|---|
| 2026 `vga_adapter` may use different parameter or port names, or may not support 320×240 × 9-bit | Check the course VGA Adapter page in week 8; if it can't, fall back to 160×120 (halve geometry constants in `params.vh`, coordinate widths −1) | Tony |
| Background `.mif` for 320×240 | Generate an all-zero `.mif` with a script, or use the adapter's default | Tony |
| Keyboard unreliable on the demo day | Debug mode (SW + KEY) is a full replacement | Tony |
| Integration late | Weekly build-up; tagged milestone versions | both |
| Lab boards crowded near the deadline | DESim for VGA work | both |
| Game balance (too hard or too easy to aim) | Scaling constants live in one place; tune using the golden model | Will |

Open items to confirm with our TA: whether HEX-only info display (decision D8, a change from the proposal) is fine; whether the debug-mode demo is acceptable for M1.

---

## 12. Citations & AI policy

- `vga_adapter` and its demos: course VGA Adapter package (Prof. Brown, ECE241). Cite in the file header, list any modifications.
- `PS2_Controller`: DE1-SoC IP cores from the course page (originally from the Altera University Program). Cite likewise.
- This manual was drafted with help from an AI assistant (Claude) and reviewed by the team. Per the course AI policy, **all project Verilog is written by us**, and each of us must be able to explain every line of our modules to the TA.

---

## Appendix A: PS/2 scan codes (Set 2)

| Key | Make | Key | Make |
|---|---|---|---|
| `0` | `45` | `5` | `2E` |
| `1` | `16` | `6` | `36` |
| `2` | `1E` | `7` | `3D` |
| `3` | `26` | `8` | `3E` |
| `4` | `25` | `9` | `46` |
| `-` | `4E` | Backspace | `66` |
| Tab | `0D` | Enter | `5A` |
| Break prefix | `F0` | Extended prefix | `E0` |

Keypad Enter is `E0 5A`, which `coef_entry` may treat as Enter.

## Appendix B: Python golden model

Use this to generate expected values for testbenches and to tune the game. It mirrors §5 and §6.2 bit-for-bit (Python integers; `>>` is a floor shift like Verilog's `>>>`).

```python
FRAC, W, H, PR = 24, 320, 240, 4
OBS = [(100, 140, 120, 200), (180, 210, 40, 100), (230, 260, 150, 240)]

def wall(x, y):
    return any(x0 <= x < x1 and y0 <= y < y1 for x0, x1, y0, y1 in OBS)

def shoot(a, b, c, x0, y0, tx, ty, dirn):
    """Returns (result, pixels_plotted). result in {'off', 'wall', 'hit'}."""
    A, B, C = a << 8, b << 17, c
    Y, D1, D2, D3 = 0, C + A + B, 6 * C + 2 * A, 6 * C
    sx, cy, n = x0, y0, 0
    while True:
        sx += -1 if dirn else 1                       # WAIT_TICK
        Y, D1, D2 = Y + D1, D1 + D2, D2 + D3
        ny = y0 - (Y >> FRAC)                         # CALC
        if not 0 <= sx < W:
            return 'off', n
        step = 1 if ny > cy else -1
        rows = [cy] if ny == cy else range(cy + step, ny + step, step)
        for fy in rows:                               # FILL
            if not 0 <= fy < H:      return 'off', n
            if wall(sx, fy):         return 'wall', n
            if abs(sx - tx) <= PR and abs(fy - ty) <= PR:
                return 'hit', n
            n += 1
        cy = ny

print(shoot(0, 0, 0, 16, 150, 303, 150, 0))   # ('wall', 83)
```

Example hitting shots (P1 at (16, y1) → P2 at (303, y2)):

| y1 | y2 | a | b | Result (pixels plotted) |
|---|---|---|---|---|
| 150 | 150 | −161 | 91 | hit (282) |
| 150 | 150 | −425 | 241 | hit (345), high lob over O2 |
| 80 | 180 | −114 | 20 | hit (282) |
| 170 | 60 | −282 | 209 | hit (309) |
| 60 | 60 | −111 | 63 | hit (282) |
| 60 | 60 | 153 | −88 | hit (288), dips under and curves back up |

Tuning statistics from the model, searching near the "end at the target" line: every position pair tried had at least ~300–1000 hitting `(a, b)` pairs, with `a` mostly in −500…+300 and `b` in −100…+300. Even with debug mode's ×4 steps (§6.7), every pair tried, including the extremes y = 50 / 177, still had 9–79 reachable hits.
