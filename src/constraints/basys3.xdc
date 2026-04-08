## Clock signal
set_property PACKAGE_PIN W5 [get_ports clk]
set_property IOSTANDARD LVCMOS33 [get_ports clk]
create_clock -add -name sys_clk_pin -period 10.00 -waveform {0 5} [get_ports clk]

## Reset (Center Button)
set_property PACKAGE_PIN U18 [get_ports rst]
set_property IOSTANDARD LVCMOS33 [get_ports rst]

## Switches (Input Latent Vector Z)
## We use SW0 and SW1 to change the input "Noise" to generate different images
set_property PACKAGE_PIN V17 [get_ports {z_in[0]}]
set_property IOSTANDARD LVCMOS33 [get_ports {z_in[0]}]

set_property PACKAGE_PIN V16 [get_ports {z_in[1]}]
set_property IOSTANDARD LVCMOS33 [get_ports {z_in[1]}]

## LEDs (Output 3x3 Image)
## We map the 9 pixels of the GAN output to LED 0 through LED 8
## Layout: LED 0-2 (Row 1), LED 3-5 (Row 2), LED 6-8 (Row 3)

# Pixel 0 (Bottom Right / Start)
set_property PACKAGE_PIN U16 [get_ports {pixels[0]}]
set_property IOSTANDARD LVCMOS33 [get_ports {pixels[0]}]

# Pixel 1
set_property PACKAGE_PIN E19 [get_ports {pixels[1]}]
set_property IOSTANDARD LVCMOS33 [get_ports {pixels[1]}]

# Pixel 2
set_property PACKAGE_PIN U19 [get_ports {pixels[2]}]
set_property IOSTANDARD LVCMOS33 [get_ports {pixels[2]}]

# Pixel 3
set_property PACKAGE_PIN V19 [get_ports {pixels[3]}]
set_property IOSTANDARD LVCMOS33 [get_ports {pixels[3]}]

# Pixel 4 (Center Pixel)
set_property PACKAGE_PIN W18 [get_ports {pixels[4]}]
set_property IOSTANDARD LVCMOS33 [get_ports {pixels[4]}]

# Pixel 5
set_property PACKAGE_PIN U15 [get_ports {pixels[5]}]
set_property IOSTANDARD LVCMOS33 [get_ports {pixels[5]}]

# Pixel 6
set_property PACKAGE_PIN U14 [get_ports {pixels[6]}]
set_property IOSTANDARD LVCMOS33 [get_ports {pixels[6]}]

# Pixel 7
set_property PACKAGE_PIN V14 [get_ports {pixels[7]}]
set_property IOSTANDARD LVCMOS33 [get_ports {pixels[7]}]

# Pixel 8 (Top Left / End)
set_property PACKAGE_PIN V13 [get_ports {pixels[8]}]
set_property IOSTANDARD LVCMOS33 [get_ports {pixels[8]}]

## Configuration options
set_property CONFIG_VOLTAGE 3.3 [current_design]
set_property CFGBVS VCCO [current_design]