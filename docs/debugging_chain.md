# Audio GAN Simulation — The Debugging Chain

## Overview

We started with one symptom: **`XXXXXXXX` everywhere in the waveform viewer**. Fixing it revealed three more bugs hiding underneath, each one masked by the previous. The bugs had to be resolved in exact order — skipping ahead would not have helped because the real symptoms only became visible after the layer above was clean.

---

## Step 1: XXXXXXXX → All Zeros

### Symptom
Every signal in the Vivado waveform viewer showed `XXXXXXXX` — the simulation appeared completely broken.

### Cause
Verilog `integer` variables (`i`, `k`, `gen_start_time`, `gen_end_time`) were declared but never initialized. In Verilog simulation, uninitialized integers remain `X` until first assigned. Since `i` and `k` were used as loop variables inside `always @(posedge clk)` reset blocks, they were `X` before the first clock edge — and `X` propagates through any arithmetic that touches it.

### Fix
```verilog
integer i;
initial i = 0;   // ← added
```

### What happened next
The X's disappeared. But every output became **`0000000`**. The control path was now clean (FSM states, counters all worked), but the data path produced nothing. **The zeros were hiding behind the X's** — when weights are X, `X × z = X` masks all downstream behavior. Once X was gone, we could see the real problem.

---

## Step 2: All Zeros → Values Appear (but wrong)

### Symptom
Generator FSM ran correctly through all states, `gen_done` asserted on time, but every sample in `sample_buf` was zero. The neural network computed `0 × input = 0` for every neuron.

### Cause
The RTL loads weights with `$readmemh("audio_w_g2.mem", W_g2)` — a **relative filename**. Vivado's xsim simulator runs from:
```
.../gan_fpga.sim/sim_1/behav/xsim/
```
But this directory did not exist. The weight files were in `src/weights/`. When `$readmemh` cannot find the file, it **silently does nothing** — no error, no warning. All weight arrays keep their default value of zero.

### Fix
```bash
mkdir -p .../gan_fpga.sim/sim_1/behav/xsim/
cp src/weights/audio_*.mem .../gan_fpga.sim/sim_1/behav/xsim/
```

### What happened next
Weights loaded. MAC operations produced real non-zero products. Hidden neurons activated through ReLU. Sigmoid outputs appeared. **But sample values showed 1.55, 1.43, 1.53** — impossible for sigmoid, which mathematically cannot exceed 1.0. **The bad sigmoid was hiding behind the zero weights** — with zero weights, every pre-sigmoid input was near zero, and sigmoid(0) = 0.5 worked correctly. The LUT bug only showed up when real intermediate values hit the corrupted entries.

---

## Step 3: Values > 1.0 → Correct Waveforms

### Symptom
Samples like `0x018E` (1.5547 in Q8.8) appeared in the output. Sigmoid output must be in [0, 1], so any value above `0x0100` (1.0) indicates a bug.

### Cause
The 256-entry sigmoid lookup table had its **lower half (indices 0–127) completely wrong**. These entries correspond to negative inputs (sigmoid values should be 0 to 0.5). Instead of ramping from 0 to 124, they ramped from 0 to **398** — far beyond the valid maximum of 256.

```
Index 64:  sigmoid(-4.0) should be    5, LUT had  15  (3× too high)
Index 96:  sigmoid(-2.0) should be   31, LUT had 139  (4.5× too high)
Index 112: sigmoid(-1.0) should be   69, LUT had 290  (4.2× too high)
Index 127: sigmoid(-0.06) should be 124, LUT had 398  (3.2× too high)
```

When the neural network produced a moderately negative pre-activation (common in trained networks), the LUT returned values like 398/256 = 1.55 instead of the correct 0.48. The upper half (indices 128–255, positive inputs) was approximately correct, which is why the square wave test (which drives sigmoid into saturation at 0 and 1) looked nearly perfect.

### Fix
Regenerated all 256 entries using the correct formula:
```python
for i in range(256):
    x = (i - 128) / 16.0
    lut[i] = round(sigmoid(x) * 256)
```

### What happened next
All outputs correctly bounded in [0, 1]. Waveforms matched the Python golden model. The **sine wave had a smooth curve, the square wave had sharp transitions, the kick drum had the right decay envelope**.

---

## Step 4: Test 5 Timeout

### Symptom
```
ERROR: Testbench timeout!
```
Tests 1–4 passed, but the 8-timbre sweep in Test 5 was killed by the watchdog timer.

### Cause
Each test takes ~11.3 ms of simulation time (dominated by UART transmission: 130 bytes at 115200 baud). Tests 1–4 consumed ~45 ms. Test 5 sweeps 8 timbres × 11.3 ms = ~90 ms. Total ~136 ms exceeded the 50 ms timeout.

### Fix
Increased watchdog from `#50_000_000` to `#200_000_000` (50 ms → 200 ms).

---

## Step 5: Misleading Latency Number

### Symptom
Testbench reported:
```
Generation latency: 11,302,385 ns (1,130,238 cycles)
```
This suggested the neural network takes 11.3 ms per inference — worse than a GPU.

### Cause
The measurement was from `gen_start` to `led[15:12] == 4'b1000` (the `ST_DONE` FSM state). This includes the **entire UART byte stream** (130 bytes × 86.8 µs/byte ≈ 11.3 ms). The actual neural network computation (start → `gen_done`) is only **~1,300 cycles = ~13 µs**.

### Fix
Added separate timing measurement:
```verilog
wait(dut.gen_done == 1'b1);    // inference: ~13 µs
infer_end_time = $time;
wait(led[15:12] == 4'b1000);   // full cycle: ~11.3 ms
gen_end_time = $time;
```

Now reports:
- **Inference latency: ~13 µs** — the real neural network speed
- **Total cycle: ~11.3 ms** — dominated by 115200 baud serial I/O

---

## The Chain

```
XXXXXXXX ──fix integers──► 0000000 ──copy .mem files──► values > 1.0 ──fix sigmoid LUT──► correct waveforms
                                                                                            │
                                                                              timeout ◄─────┘
                                                                                │
                                                                          fix watchdog
                                                                                │
                                                                        wrong latency ◄────┘
                                                                                │
                                                                         separate timing
```

Each bug was masking the next. You could not see the sigmoid LUT corruption until real weights were loaded. You could not see the weight-loading failure until the X propagation was fixed. **The order matters.**
