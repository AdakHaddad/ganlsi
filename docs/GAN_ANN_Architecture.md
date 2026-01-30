# GAN-ANN FPGA Implementation
## 29th LSI Design Contest - Level 4 (Advanced)
## Evolution: ANN Accelerator (2024) → GAN Training System (2025)

---

## Architecture Overview

This project demonstrates the evolution from a basic ANN accelerator to a complete
Generative Adversarial Network (GAN) training system, reusing the 6×6 Systolic Array
from last year's contest submission.

### Key Innovation
- **On-Chip Training**: Complete backpropagation with weight updates on FPGA
- **Reuse of Existing IP**: Leverages proven 6×6 Systolic Array from ANN accelerator
- **Real-time Generation**: Generate 3×3 pixel images in hardware

---

## System Architecture

```
┌─────────────────────────────────────────────────────────────────────┐
│                        GAN-ANN Top Module                           │
│                         (gan_ann_top.v)                             │
├─────────────────────────────────────────────────────────────────────┤
│                                                                     │
│   ┌─────────────┐     ┌─────────────────┐     ┌──────────────┐     │
│   │   Button    │────▶│  GAN Controller │◀───▶│  Weight Mem  │     │
│   │  Interface  │     │  (gan_ctrl.v)   │     │ (gan_wm.v)   │     │
│   └─────────────┘     └────────┬────────┘     └──────────────┘     │
│                                │                                    │
│                    ┌───────────▼───────────┐                       │
│                    │    ANN Accelerator    │                       │
│                    │    (axis_ann.v)       │                       │
│                    │  ┌─────────────────┐  │                       │
│                    │  │  6×6 Systolic   │  │                       │
│                    │  │     Array       │  │                       │
│                    │  └─────────────────┘  │                       │
│                    │  ┌─────────────────┐  │                       │
│                    │  │   Sigmoid LUT   │  │                       │
│                    │  │  (256 entries)  │  │                       │
│                    │  └─────────────────┘  │                       │
│                    └───────────────────────┘                       │
│                                │                                    │
│                    ┌───────────▼───────────┐                       │
│                    │    Backpropagation    │                       │
│                    │    (gan_backprop.v)   │                       │
│                    └───────────────────────┘                       │
│                                                                     │
│   ┌─────────────┐     ┌─────────────────┐     ┌──────────────┐     │
│   │  7-Segment  │     │   UART TX/RX    │     │  LED Status  │     │
│   │   Display   │     │   (uart.v)      │     │   Outputs    │     │
│   └─────────────┘     └─────────────────┘     └──────────────┘     │
│                                                                     │
└─────────────────────────────────────────────────────────────────────┘
```

---

## Neural Network Architecture

### Generator (G)
```
Input Layer:    2 neurons (latent vector z)
                    │
                    ▼
Hidden Layer:   3 neurons + ReLU activation
                    │
                    ▼
Output Layer:   9 neurons + Sigmoid activation
                (3×3 pixel image)
```

### Discriminator (D)
```
Input Layer:    9 neurons (3×3 pixel image)
                    │
                    ▼
Hidden Layer:   3 neurons + ReLU activation
                    │
                    ▼
Output Layer:   1 neuron + Sigmoid activation
                (Real/Fake probability)
```

---

## Fixed-Point Format

- **Format**: Q6.10 (matching ANN accelerator)
- **Total bits**: 16
- **Integer bits**: 6 (including sign)
- **Fractional bits**: 10
- **Range**: -32.0 to +31.999

### Conversion Examples:
| Float Value | Q6.10 Representation |
|-------------|---------------------|
| 1.0         | 1024 (0x0400)       |
| 0.5         | 512 (0x0200)        |
| 0.1         | 102 (0x0066)        |
| -0.5        | -512 (0xFE00)       |

---

## Training Flow

```
1. IDLE
     │
     ▼ [Train Button]
2. LOAD_G_WEIGHTS ─── Load Generator weights to ANN
     │
     ▼
3. RUN_GENERATOR ──── Forward pass: z → G(z)
     │
     ▼
4. LOAD_D_WEIGHTS ─── Load Discriminator weights
     │
     ▼
5. RUN_D_REAL ─────── D(x_real) → should output ~1.0
     │
     ▼
6. RUN_D_FAKE ─────── D(G(z)) → should output ~0.0
     │
     ▼
7. BACKPROP_D ─────── Compute ∂L_D/∂W_D
     │
     ▼
8. BACKPROP_G ─────── Compute ∂L_G/∂W_G
     │
     ▼
9. UPDATE_WEIGHTS ─── W = W - lr * ∇W
     │
     ▼
10. [epoch < MAX] ──▶ Go to step 2
     │
     ▼
11. DONE
```

---

## File Structure

```
ganlsi/
├── ANN/                        # Previous year's ANN accelerator
│   └── rtl/
│       └── axis_ann.v          # 6×6 Systolic Array ANN
│
├── src/
│   ├── rtl/
│   │   ├── gan_ann_top.v       # Top module
│   │   ├── gan_controller.v    # GAN orchestration FSM
│   │   ├── gan_backprop.v      # Backpropagation engine
│   │   ├── gan_weight_mem.v    # Trainable weight storage
│   │   ├── generator.v         # Standalone generator
│   │   ├── discriminator.v     # Standalone discriminator
│   │   ├── sigmoid_lut.v       # Sigmoid LUT (Q8.8)
│   │   └── uart.v              # UART TX/RX
│   │
│   ├── tb/
│   │   ├── gan_ann_tb.v        # System testbench
│   │   └── gan_tb.v            # Basic GAN testbench
│   │
│   ├── constraints/
│   │   └── basys3.xdc          # Basys 3 pin constraints
│   │
│   ├── scripts/
│   │   ├── build.tcl           # Vivado build script
│   │   └── build.bat           # Windows build batch
│   │
│   └── python/
│       └── gan_golden_model.py # Python reference model
│
└── docs/
    └── GAN_ANN_Architecture.md # This document
```

---

## Resource Utilization (Estimated)

| Resource | Used | Available | Utilization |
|----------|------|-----------|-------------|
| LUT      | ~3500| 20800     | 17%         |
| FF       | ~2000| 41600     | 5%          |
| BRAM     | 8    | 50        | 16%         |
| DSP      | 36   | 90        | 40%         |

---

## Demonstration Modes

### Training Mode (BTNU)
1. Press BTNU to start training
2. LEDs show epoch count (0-100)
3. 7-segment displays discriminator output
4. Training completes when LED[11] lights up

### Generate Mode (BTNL)
1. Press BTNL to generate image
2. Uses random latent vector from LFSR
3. Generated image sent via UART
4. 7-segment shows center pixel value

### Reset Mode (BTNR)
- Press BTNR to reset weights to initial values
- Clears epoch counter

---

## Target Image

The GAN learns to generate a "cross" pattern:
```
┌───┬───┬───┐
│ 0 │ 1 │ 0 │
├───┼───┼───┤
│ 1 │ 1 │ 1 │
├───┼───┼───┤
│ 0 │ 1 │ 0 │
└───┴───┴───┘
```

---

## Key Features for Contest

1. **Evolution Story**: Clear progression from ANN → GAN
2. **IP Reuse**: 6×6 Systolic Array from previous contest
3. **On-Chip Training**: Complete backpropagation in hardware
4. **Real-Time**: 100 MHz operation, ~50 cycles per forward pass
5. **Interactive**: Button-controlled training and generation
6. **Verification**: Python golden model for accuracy check

---

## Future Extensions

- Larger image sizes (using tiled processing)
- Conditional GAN for multiple patterns
- VGA visualization of generated images
- USB interface for PC control
- Multiple training samples

---

*29th LSI Design Contest - Level 4 (Advanced)*
*Target: Basys 3 (Artix-7 XC7A35T-1CPG236C)*
