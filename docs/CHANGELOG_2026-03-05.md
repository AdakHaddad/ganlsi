# Changelog — 2026-03-05

## Summary

Major refactoring of the GAN FPGA project for the 29th LSI Design Contest.
The monolithic `gan_top` was split into two separate top-level modules:
a **simplified demo wrapper** (`gan_top`) for live Basys 3 demonstration and
a **full training top** (`gan_ann_top`) preserving the complete GAN training
pipeline. The sigmoid LUT values were recalculated for accuracy, and
constraints / testbenches were updated accordingly.

---

## 1. `src/rtl/gan_top.v` — Rewritten as Basys 3 Demo Wrapper

**Before:** Full GAN training system containing generator, discriminator, 11-state
training FSM, LFSR random number generator, button edge-detection, 7-segment
hex display, and UART tie-off.

**After:** Minimal demo wrapper around the generator only.

| Aspect | Old | New |
|--------|-----|-----|
| Inputs | clk, rst_n, btn_train, btn_generate, uart_rx | clk, rst (active-high), z_in[1:0] |
| Outputs | led[15:0], seg[6:0], an[3:0], uart_tx | pixels[8:0] |
| Discriminator | Instantiated | Removed |
| Training FSM | 11 states (IDLE→DONE) | Removed |
| LFSR | 16-bit PRNG | Removed |
| 7-Segment Display | Hex display of discriminator output | Removed |
| UART | Directly tied off | Removed |

**Key new behavior:**
- SW[1:0] selects one of 4 latent vector combinations (±0.5 in Q8.8).
- Generator auto-starts after reset and re-triggers when switches change.
- 9 LED outputs display the 3×3 generated image, thresholded at 0.5 (Q8.8 = 128).
- Center button (U18) provides active-high reset (inverted to rst_n internally).

---

## 2. `src/rtl/gan_ann_top.v` — Renamed & Cleaned Full Training Top

**Before:** Module was named `gan_top` and included unused VGA ports and extra
button inputs.

**After:** Renamed to `gan_ann_top`. Removed unused peripherals.

**Changes:**
- Module renamed: `gan_top` → `gan_ann_top`
- Removed ports: `btn_reset`, `btn_mode`, `vga_hsync`, `vga_vsync`, `vga_r[3:0]`, `vga_g[3:0]`, `vga_b[3:0]`
- Removed `btn_reset_sync` synchronizer and `reset_trigger` edge detect
- Removed weight-reset logic from IDLE state (was triggered by `reset_trigger`)
- Removed VGA tie-off assignments

---

## 3. `src/rtl/sigmoid_lut.v` — LUT Values Recalculated

The 256-entry sigmoid lookup table was regenerated with the correct formula:

```
lut[i] = round(sigmoid((i - 128) / 16) * 256)
```

**Key corrections:**
- Indices 24–28: changed from 1 → 0 (values were too high for deep-negative inputs)
- Indices 37–45: changed from 2–3 → 1 (smoother transition in lower tail)
- Mid-range values (indices 60–230) adjusted for better symmetry around index 128
- Upper saturation now reaches 256 at index 228 instead of index 206
- Comments updated to clarify the index-to-x mapping: `index i → x = (i−128)/16`

---

## 4. `src/constraints/basys3.xdc` — Simplified for Demo

**Before:** Full constraints for 16 LEDs, 4 buttons, UART, 7-segment display, and
VGA output.

**After:** Minimal constraints matching the new `gan_top` demo wrapper.

| Signal | Pin(s) |
|--------|--------|
| `clk` | W5 (100 MHz) |
| `rst` | U18 (center button, active-high) |
| `z_in[0]` | V17 (SW0) |
| `z_in[1]` | V16 (SW1) |
| `pixels[0:8]` | U16, E19, U19, V19, W18, U15, U14, V14, V13 (LED0–LED8) |

Removed: UART (B18/A18), 7-segment (W7 etc.), VGA (G19 etc.), buttons (T18, W19, T17, U17), LEDs 9–15, bitstream config options.

---

## 5. `src/tb/gan_ann_tb.v` — Testbench Updated

Updated to match the cleaned `gan_ann_top` module:

- Removed `btn_reset`, `btn_mode` register declarations
- Removed VGA wire declarations and port connections
- Removed "Test 1: Reset Weights" (no longer supported)
- Renumbered tests: old Test 2→1, 3→2, 4→3, 5→4

---

## 6. New Files Added (Untracked)

### 6.1 Audio Synthesizer GAN (`audio_gan_top`)

A complete real-time neural audio synthesis system. The GAN generator produces
one period of an analog-style waveform (64 samples) from a 4-dimensional latent
vector. The waveform is looped at a selectable fundamental frequency and output
through a PWM DAC.

**Architecture:** `z[3:0]` → Hidden (4→16, ReLU) → Output (16→64, Sigmoid) → PWM DAC

**I/O mapping:**
| Signal | Pin(s) | Function |
|--------|--------|----------|
| `z_in[3:0]` | SW0–SW3 | Latent vector (16 timbral variations) |
| `sound_sel[2:0]` | SW4–SW6 | Timbre bank select (8 waveforms) |
| `pitch_sel[1:0]` | SW14–SW15 | Fundamental frequency (125/250/500/1kHz) |
| `btn_gen` | BTNU (T18) | Manual generate trigger |
| `rst` | BTNC (U18) | Active-high reset |
| `pwm_out` | JA[0] (J1) | PWM audio output (needs external RC filter) |
| `uart_tx` | A18 | Streams 64 Q8.8 samples to PC (115200 baud) |
| `led[15:0]` | LED0–LED15 | FSM state [15:12], timbre [11:9], VU meter [7:0] |

**8 pre-trained timbres:** sine, sawtooth, square, triangle, kick, snare, bass, pluck

**FSM flow:** IDLE → GENERATE → WAIT_GEN → UART_SEND (header+64×HI/LO+footer) → PLAYBACK

**RTL files:**

| File | Lines | Description |
|------|-------|-------------|
| `src/rtl/audio_gan_top.v` | 351 | Top-level: FSM, sample buffer, playback controller, UART protocol, LED status. Auto-regenerates on switch change or button press. |
| `src/rtl/audio_waveform_generator.v` | 215 | Neural network engine: sequential MAC over 2 layers with multi-timbre weight bank selection. Weights loaded from `.mem` files via `$readmemh`. Uses block RAM (`rom_style = "block"`). |
| `src/rtl/pwm_dac.v` | 30 | Simple 8-bit PWM DAC. 256-cycle period → 390 kHz carrier at 100 MHz. Compares 8-bit unsigned sample against a free-running counter. |

**Testbench:** `src/tb/audio_gan_tb.v` (249 lines)
- Test 1: Auto-generate on boot (sine), measures inference + UART latency
- Test 2: Timbre change → sawtooth
- Test 3: Square wave with different latent vector
- Test 4: Kick drum at 1 kHz pitch
- Test 5: Sweep all 8 timbres, reports sample values
- Runs PWM output for 500 µs, includes 200 ms watchdog

**Constraints:** `src/constraints/audio_basys3.xdc` (79 lines)
- clk (W5), rst (U18), btn_gen (T18)
- z_in[3:0] (V17, V16, W16, W17), sound_sel[2:0] (W15, V15, W14)
- pitch_sel[1:0] (U1, T1), pwm_out (J1), uart_tx (A18), led[15:0]

---

### 6.2 Sprite GAN (`sprite_gan_top`)

An 8×8 pixel art sprite generator with a multi-sprite weight bank.
Generates 64-pixel images from a 4-dimensional latent vector, with 8
selectable sprite types. Output is sent via UART to a PC visualizer.

**Architecture:** `z[3:0]` → Hidden (4→16, ReLU) → Output (16→64, Sigmoid)

**I/O mapping:**
| Signal | Pin(s) | Function |
|--------|--------|----------|
| `z_in[3:0]` | SW0–SW3 | Latent vector (16 combinations) |
| `sprite_sel[2:0]` | SW4–SW6 | Sprite type select (8 sprites) |
| `btn_gen` | BTNU (T18) | Generate + send via UART |
| `rst` | BTNC (U18) | Active-high reset |
| `uart_tx` | A18 | Streams 64 Q8.8 pixel values to PC |
| `led[15:0]` | LED0–LED15 | FSM state [15:12], sprite [11:9], first-row pixels [7:0] |

**8 pre-trained sprites:** smiley, heart, arrow, diamond, star, cross, invader, skull

**RTL files:**

| File | Lines | Description |
|------|-------|-------------|
| `src/rtl/sprite_gan_top.v` | 285 | Top-level: FSM, pixel latch, UART protocol (0xAA + 64×[HI,LO] + 0x55), LED status. Auto-regenerates on switch change. |
| `src/rtl/sprite_generator.v` | 244 | Generator neural network: 2-layer MLP with multi-sprite weight bank. Uses array-based z_in and pixel outputs. Sigmoid applied via time-multiplexed LUT. |
| `src/rtl/sprite_discriminator.v` | 173 | Discriminator neural network: 64→16 (ReLU) → 1 (Sigmoid). Single set of weights (not banked). For training/evaluation, not used in demo top. |

**Testbench:** `src/tb/sprite_gan_tb.v` (322 lines)
- Test 1: Sprite 0 (smiley), z=[0.5, -0.3, 0.7, -0.1] — prints 8×8 ASCII art + raw Q8.8 values
- Test 2: Sprite 1 (heart), z=[+0.5 all]
- Test 3: Sprite 6 (invader), z=[-0.5 all]
- Test 4: Sweep all 8 sprites, counts active pixels per sprite, prints ASCII art
- Reports pass/fail count, includes 5M-cycle watchdog

**Constraints:** `src/constraints/sprite_basys3.xdc` (95 lines)
- Same layout as audio but without pitch_sel and pwm_out
- Adds uart_tx (A18) for PC communication

---

### 6.3 Pre-Trained Weight Files (`src/weights/`)

Q8.8 fixed-point weights in hex `.mem` format (loaded via `$readmemh`).

**Audio GAN weights (8 timbres banked):**
| File | Size | Content |
|------|------|---------|
| `audio_w_g2.mem` | 3 KB | Generator hidden-layer weights (8×16×4 = 512 entries) |
| `audio_b_g2.mem` | 768 B | Generator hidden-layer biases (8×16 = 128 entries) |
| `audio_w_g3.mem` | 49 KB | Generator output-layer weights (8×64×16 = 8192 entries) |
| `audio_b_g3.mem` | 3 KB | Generator output-layer biases (8×64 = 512 entries) |
| `audio_w_d2.mem` | 49 KB | Discriminator hidden weights |
| `audio_b_d2.mem` | 768 B | Discriminator hidden biases |
| `audio_w_d3.mem` | 768 B | Discriminator output weights |
| `audio_b_d3.mem` | 48 B | Discriminator output bias |

**Sprite GAN weights (8 sprites banked):**
| File | Size | Content |
|------|------|---------|
| `sprite_w_g2.mem` | 3 KB | Generator hidden weights |
| `sprite_b_g2.mem` | 768 B | Generator hidden biases |
| `sprite_w_g3.mem` | 49 KB | Generator output weights |
| `sprite_b_g3.mem` | 3 KB | Generator output biases |
| `sprite_w_d2.mem` | 49 KB | Discriminator hidden weights |
| `sprite_b_d2.mem` | 768 B | Discriminator hidden biases |
| `sprite_w_d3.mem` | 768 B | Discriminator output weights |
| `sprite_b_d3.mem` | 48 B | Discriminator output bias |
| `sprite_weights.vh` | 14 KB | Verilog header with inline weight parameters |
| `sprite_weights_params.vh` | 70 KB | Extended parameter file |

---

### 6.4 Python Golden Models & Visualization

| File | Description |
|------|-------------|
| `src/python/audio_gan_golden.py` | Audio GAN golden reference in Python (floating-point). Trains and exports Q8.8 weights to `.mem` files for 8 timbres. |
| `src/python/gan_sprite_golden.py` | Sprite GAN golden reference. Trains on 8×8 pixel art patterns and exports weights. |
| `src/python/fpga_verification.py` | Error analysis script comparing Python float vs Q8.8 fixed-point simulation. Generates verification data. |
| `src/python/audio_visualizer.py` | PC-side UART receiver + audio player. Receives waveforms from FPGA and visualizes/plays them. |
| `src/python/sprite_visualizer.py` | PC-side UART receiver for sprites. Displays received 8×8 images. |
| `src/python/generate_figures.py` | Generates block diagram and waveform comparison figures for the 2-page contest summary (outputs to `docs/figs/`). |
| `src/python/gan_presentation_demo.py` | Extended training demo showing cross pattern convergence for presentation. |

---

### 6.5 Build Scripts

| File | Description |
|------|-------------|
| `src/scripts/build_audio_gan.tcl` | Vivado build script for audio GAN (synth → implement → bitstream) |
| `src/scripts/build_sprite_gan.tcl` | Vivado build script for sprite GAN |
| `src/scripts/setup_audio_gan.tcl` | Vivado project creation for audio GAN |
| `src/scripts/setup_sprite_gan.tcl` | Vivado project creation for sprite GAN |

---

### 6.6 Documentation

| File | Description |
|------|-------------|
| `docs/audio_gan_presentation.tex` | LaTeX Beamer presentation for audio GAN demo |
| `docs/lsi_contest_summary.tex` | 2-page LaTeX summary for LSI contest submission |
| `docs/final_presentation_summary.md` | Final presentation content outline |
| `docs/golden_model_presentation.md` | Golden model validation methodology |
| `docs/judge_qa_guide.md` | Anticipated judge Q&A with prepared answers |
| `docs/presentation_script.md` | Speaker script for contest presentation |
| `docs/presentation_enhancement.md` | Ideas for improving the presentation |
| `docs/notebookLM_presentation_context.md` | Context document for NotebookLM |
| `docs/notebookLM_prompt.md` | Prompt engineering for NotebookLM |
| `docs/sim100ms.md` | Notes on 100 ms simulation run |

---

## Vivado Project

Synthesis and implementation were re-run under `src/scripts/vivado_project/`:
- Synthesis completed successfully (new `.dcp`, utilization reports generated)
- Implementation completed through bitstream generation (`gan_top.bit`)
- Timing, power, utilization, and DRC reports generated under `impl_1/`

---

## Simulation Debug Session (Evening)

Five issues were identified and resolved while bringing up behavioral simulation of the audio GAN testbench in Vivado.

### Bug 1: Uninitialized `integer` variables → XXXXXXXX in waveform

**Symptom:** Vivado waveform viewer showed `XXXXXXXX` for `i[31:0]`, `gen_start_time`, `gen_end_time`, and all sample outputs.

**Root Cause:** Verilog `integer` variables declared at module scope are not automatically initialized in simulation. They remain X until the first procedural assignment executes.

**Files affected:**
| File | Variable | Usage |
|------|----------|-------|
| `src/rtl/audio_waveform_generator.v:105` | `integer i` | Loop index in reset block |
| `src/rtl/audio_gan_top.v:223` | `integer k` | Loop index in reset block |
| `src/tb/audio_gan_tb.v` | `integer i, gen_start_time, gen_end_time` | Loop and timing variables |

**Fix:** Added `initial` blocks or inline initialization:
```verilog
integer i;
initial i = 0;
```

---

### Bug 2: Weight files not found by `$readmemh` → all outputs zero

**Symptom:** After fixing X values, all outputs became `0000000`. Generator FSM sequenced correctly but produced zero samples.

**Root Cause:** `$readmemh("audio_w_g2.mem", ...)` uses a relative path. Vivado xsim runs from `.../gan_fpga.sim/sim_1/behav/xsim/`, but this directory did not exist in the base `gan_fpga` project. The `.mem` files were only in `src/weights/`.

**Fix:**
```bash
mkdir -p src/scripts/vivado_project/gan_fpga.sim/sim_1/behav/xsim/
cp src/weights/audio_*.mem src/scripts/vivado_project/gan_fpga.sim/sim_1/behav/xsim/
```

**Permanent fix:** Add `.mem` files as simulation sources in Vivado (`Add Sources > Add Simulation Sources`).

---

### Bug 3: Sigmoid LUT lower half corrupted → sample values exceeding 1.0

**Symptom:** Samples like `0x018E` (1.5547), `0x0189` (1.5352). Sigmoid should output [0, 1.0] only.

**Root Cause:** The first 128 entries of the 256-entry sigmoid LUT (indices 0–127, negative inputs) had completely wrong values, increasing from 0 to **398** instead of correctly increasing from 0 to 124.

| Index | Old (wrong) | Correct | Represents |
|-------|-------------|---------|------------|
| 64    | 15          | 5       | sigmoid(−4.0) = 0.018 |
| 96    | 139         | 31      | sigmoid(−2.0) = 0.119 |
| 112   | 290         | 69      | sigmoid(−1.0) = 0.269 |
| 127   | 398         | 124     | sigmoid(−0.06) = 0.484 |

The upper half (128–255) also had minor errors of 5–10 counts.

**Fix:** Regenerated all 256 entries using the correct formula:
```
lut[i] = round(sigmoid((i − 128) / 16) × 256)
```
File: `src/rtl/sigmoid_lut.v` — full rewrite of LUT case statement.

---

### Bug 4: Testbench timeout during 8-timbre sweep

**Symptom:** `ERROR: Testbench timeout!` at TEST 5.

**Root Cause:** Each test takes ~11.3 ms (UART: 130 bytes at 115200 baud). Tests 1–4 = ~45 ms. Test 5 sweeps 8 timbres = ~90 ms. Total ~136 ms exceeds the 50 ms watchdog.

**Fix:** Increased timeout from `#50_000_000` to `#200_000_000` in `src/tb/audio_gan_tb.v`.

---

### Bug 5: Misleading latency measurement (11.3 ms vs actual 13 µs)

**Symptom:** Report said "Generation latency: 11,302,385 ns" — but neural inference actually takes ~1,300 cycles = 13 µs.

**Root Cause:** Testbench measured from start to `led[15:12] == 4'b1000` (ST_DONE), which includes the full UART transmission (~11.3 ms). The actual inference is start → `gen_done`.

**Fix:** Added separate `infer_end_time` variable:
```verilog
wait(dut.gen_done == 1'b1);    // inference only: ~13 µs
infer_end_time = $time;
wait(led[15:12] == 4'b1000);   // full cycle: ~11.3 ms
gen_end_time = $time;
```
Now reports both **inference latency** (~13 µs) and **total cycle** (~11.3 ms).

---

### Files Modified (Debug Session)

| File | Change |
|------|--------|
| `src/rtl/sigmoid_lut.v` | Full LUT rewrite — 256 correct sigmoid values |
| `src/rtl/audio_waveform_generator.v` | Added `initial i = 0` |
| `src/rtl/audio_gan_top.v` | Added `initial k = 0` |
| `src/tb/audio_gan_tb.v` | Integer init, inference timing, 200 ms timeout |
