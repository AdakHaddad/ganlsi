# GAN-LSI: Hardware GAN Implementation

A hardware implementation of a Generative Adversarial Network (GAN) targeting FPGA/LSI synthesis using Vivado.

## Overview

This project implements a simple GAN architecture in hardware (Verilog/VHDL) with a software golden model for verification. The GAN generates 3x3 binary images.

## Architecture

### Discriminator
```
Input (9) -> Hidden (3, ReLU) -> Output (1, Sigmoid)
```

### Generator
```
Input (2) -> Hidden (3, ReLU) -> Output (9, Sigmoid)
```

### Image Specification
- **Size**: 3x3 pixels (9 values flattened)
- **Pattern**: Cross pattern for verification
  ```
  0 1 0
  1 1 1
  0 1 0
  ```

## Project Structure

```
ganlsi/
├── README.md              # This file
├── planning.md            # Development planning & tools
├── gan_golden_model.m     # MATLAB/Octave golden model
└── rtl/                   # (Planned) Verilog/VHDL source
    ├── discriminator.v
    ├── generator.v
    └── top.v
```

## Golden Model

The MATLAB/Octave golden model (`gan_golden_model.m`) serves as the reference implementation for hardware verification.

### Running the Golden Model

```matlab
% In MATLAB or Octave
run('gan_golden_model.m')
```

### Verification Target
- **BCE Loss (Real Image, Epoch 0)**: 0.7168

### Current Status
- Forward pass structure: Verified
- Bias values: Pending extraction from specification

## Development Phases

| Phase | Description | Status |
|-------|-------------|--------|
| 1. Golden Model | Algorithm verification in Octave/MATLAB | In Progress |
| 2. RTL Design | Hardware description in Verilog/VHDL | Planned |
| 3. Synthesis | Vivado synthesis & implementation | Planned |
| 4. Verification | Compare RTL output with golden model | Planned |

## Technical Specifications

### Weight Dimensions
| Weight | Dimensions | Description |
|--------|------------|-------------|
| W_d2 | 3 x 9 | Discriminator hidden layer |
| W_d3 | 1 x 3 | Discriminator output layer |
| W_g2 | 3 x 2 | Generator hidden layer |
| W_g3 | 9 x 3 | Generator output layer |

### Activation Functions
- **ReLU**: `max(0, z)` - Hidden layers
- **Sigmoid**: `1 / (1 + exp(-z))` - Output layers

### Loss Function
Binary Cross Entropy (BCE):
```
BCE = -t * log(y) - (1-t) * log(1-y)
```

## Tools & Requirements

| Tool | Purpose | Version |
|------|---------|---------|
| MATLAB/Octave | Golden model simulation | Any recent |
| Vivado | FPGA synthesis & implementation | 2020.1+ |
| ModelSim/Verilator | RTL simulation (optional) | - |

## TODO

- [ ] Extract bias values from specification document
- [ ] Implement RTL discriminator module
- [ ] Implement RTL generator module
- [ ] Create testbench comparing RTL vs golden model
- [ ] Synthesize and verify on target FPGA

## License

[Add license information]

## Contributors

[Add contributor information]
