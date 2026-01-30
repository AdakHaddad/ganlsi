# GAN FPGA Implementation
## 29th LSI Design Contest - Level 4 (Advanced)

### Team: [Your Team Name]
### Target Board: Basys 3 (Artix-7 XC7A35T)

---

## Overview

This project implements a **Generative Adversarial Network (GAN)** entirely on FPGA hardware with:

- **On-chip training** using backpropagation and gradient descent
- **Real-time image generation** (3×3 grayscale images)
- **UART interface** for PC communication and monitoring
- **Fixed-point arithmetic** (Q8.8 format) optimized for FPGA

### Architecture

```
┌─────────────────────────────────────────────────────────────┐
│                      GAN Top Module                          │
│  ┌──────────────┐    ┌───────────────┐    ┌──────────────┐ │
│  │   Generator   │───▶│ Discriminator │───▶│   Backprop   │ │
│  │  2→3→9 (ReLU) │    │  9→3→1 (Sig)  │    │   Module     │ │
│  └──────────────┘    └───────────────┘    └──────────────┘ │
│         ▲                                        │          │
│         └────────────────────────────────────────┘          │
│                     Weight Updates                          │
│  ┌──────────────┐    ┌───────────────┐                     │
│  │ UART Control │◀──▶│   FSM Train   │                     │
│  └──────────────┘    └───────────────┘                     │
└─────────────────────────────────────────────────────────────┘
```

### Network Specifications

| Component | Architecture | Activation |
|-----------|-------------|------------|
| Generator | 2 → 3 → 9 | ReLU → Sigmoid |
| Discriminator | 9 → 3 → 1 | ReLU → Sigmoid |

- **Fixed-point format**: Q8.8 (16-bit: 1 sign + 7 integer + 8 fraction)
- **Learning rate**: 0.001 (Q1.15 format for precision)
- **Loss function**: Binary Cross-Entropy

---

## Project Structure

```
ganlsi/
├── src/
│   ├── rtl/                    # Verilog/SystemVerilog source
│   │   ├── gan_pkg.sv          # Package with constants
│   │   ├── activation_lut.sv   # Sigmoid & ReLU LUTs
│   │   ├── mac_unit.sv         # Multiply-Accumulate units
│   │   ├── generator.sv        # Generator module
│   │   ├── discriminator.sv    # Discriminator module
│   │   ├── backprop.sv         # Backpropagation logic
│   │   ├── uart.sv             # UART communication
│   │   └── gan_top.sv          # Top-level module
│   ├── tb/                     # Testbenches
│   │   └── gan_tb.sv           # Main testbench
│   ├── constraints/            # FPGA constraints
│   │   └── basys3.xdc          # Basys 3 pin mappings
│   ├── python/                 # Python tools
│   │   ├── gan_golden_model.py # Golden reference model
│   │   └── fpga_interface.py   # PC-FPGA communication
│   └── scripts/                # Build scripts
│       ├── build.tcl           # Vivado TCL script
│       └── build.bat           # Windows build script
├── spec/                       # Specification images
├── docs/                       # Documentation
├── spec.md                     # Original specification
└── README.md                   # This file
```

---

## Build Instructions

### Prerequisites

1. **Xilinx Vivado** 2020.2 or later
2. **Python 3.8+** with numpy, matplotlib, pyserial
3. **Basys 3** FPGA board

### Synthesis & Implementation

```batch
# Windows
cd src\scripts
build.bat

# Or manually with Vivado
vivado -mode batch -source build.tcl
```

### Programming the FPGA

1. Open Vivado Hardware Manager
2. Connect Basys 3 via USB
3. Program with `vivado_project/gan_fpga.runs/impl_1/gan_top.bit`

---

## Usage

### On-Board Controls

| Control | Function |
|---------|----------|
| BTNU | Start training |
| BTNL | Generate image |
| BTNC | Reset |
| LEDs [15:12] | Current state |
| LEDs [11:0] | Epoch counter |
| 7-Segment | D(x) output (hex) |

### PC Interface

```python
from fpga_interface import GANFPGAInterface

gan = GANFPGAInterface(port='COM3')
gan.connect()

# Start training
gan.start_training(epochs=100)
gan.wait_training_complete()

# Generate image
image = gan.generate_image()
print(image)

gan.disconnect()
```

### UART Protocol

| Command | Code | Description |
|---------|------|-------------|
| Train | 0x01 | Start training |
| Generate | 0x02 | Generate new image |
| Get D Output | 0x03 | Read discriminator output |
| Get Loss | 0x04 | Read loss values |

---

## Resource Utilization (Estimated)

| Resource | Used | Available | Utilization |
|----------|------|-----------|-------------|
| LUTs | ~3,000 | 20,800 | ~14% |
| FFs | ~2,000 | 41,600 | ~5% |
| DSP48 | ~20 | 90 | ~22% |
| BRAM | ~2 | 50 | ~4% |

---

## Verification Results

### Golden Model vs Hardware

```
Discriminator Forward Pass (Real Image):
  Python: y = 0.4955, BCE = 0.7021
  FPGA:   y = 127 (0.496 in Q8.8)

Generator Forward Pass (z = [0.5, 0.5]):
  Python: ~[0.499, 0.500, 0.510, ...]
  FPGA:   ~[128, 128, 131, ...] (Q8.8)
```

---

## Novel Features (Level 4)

1. **Complete On-Chip Training**: Full backpropagation implemented in hardware
2. **Efficient Fixed-Point Design**: Q8.8 format balances precision and resources
3. **UART Control Interface**: Real-time monitoring and control from PC
4. **Sigmoid LUT Optimization**: 256-entry lookup table for fast activation
5. **Parallel MAC Operations**: Utilizes DSP48 slices for matrix operations

---

## Future Improvements

- [ ] Larger image sizes (8×8, 16×16)
- [ ] Deeper networks with more layers
- [ ] ShiftCNN optimization (replace multipliers with shifts)
- [ ] Batch processing for faster training
- [ ] VGA output for real-time visualization

---

## Contest Submission Checklist

- [x] Python golden model with verified BCE loss
- [x] SystemVerilog RTL implementation
- [x] Testbench with verification
- [x] Basys 3 constraints file
- [x] Build scripts for Vivado
- [x] PC interface software
- [x] Documentation
- [ ] Final synthesis and timing verification
- [ ] Video demonstration

---

## References

1. LSI Design Contest 2025 Proceeding
2. Goodfellow et al., "Generative Adversarial Networks", 2014
3. Xilinx Artix-7 FPGA Documentation
4. Fixed-Point Arithmetic for FPGA

---

## License

This project is created for the 29th LSI Design Contest.

## Authors

- [Your Name]
- [Team Members]

---

*Generated for the 29th LSI Design Contest*
