# GAN LSI Project - Tools & Planning

## Tools Used

| Tool | Purpose | Status |
|------|---------|--------|
| Octave/MATLAB | Golden model simulation | In use |
| Vivado | FPGA synthesis & implementation | Planned |

## Project Structure

```
ganlsi/
├── gan_golden_model.m    # Golden model (Octave/MATLAB)
├── planning.md           # This file
└── rtl/                  # (Planned) Verilog/VHDL source
```

## Phases

1. **Golden Model** - Algorithm verification in Octave/MATLAB
2. **RTL Design** - Hardware description in Verilog/VHDL
3. **Synthesis** - Vivado synthesis & implementation
4. **Verification** - Compare RTL output with golden model

## Notes

- Add additional tools as needed (e.g., ModelSim, Verilator for simulation)
