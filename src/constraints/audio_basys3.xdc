## Clock signal
set_property PACKAGE_PIN W5 [get_ports clk]
set_property IOSTANDARD LVCMOS33 [get_ports clk]
create_clock -add -name sys_clk_pin -period 10.00 -waveform {0 5} [get_ports clk]

## Reset (Center Button - BTNC)
set_property PACKAGE_PIN U18 [get_ports rst]
set_property IOSTANDARD LVCMOS33 [get_ports rst]

## Generate Button (Up Button - BTNU)
set_property PACKAGE_PIN T18 [get_ports btn_gen]
set_property IOSTANDARD LVCMOS33 [get_ports btn_gen]

## Latent Vector Switches (SW0-SW3)
set_property PACKAGE_PIN V17 [get_ports {z_in[0]}]
set_property IOSTANDARD LVCMOS33 [get_ports {z_in[0]}]
set_property PACKAGE_PIN V16 [get_ports {z_in[1]}]
set_property IOSTANDARD LVCMOS33 [get_ports {z_in[1]}]
set_property PACKAGE_PIN W16 [get_ports {z_in[2]}]
set_property IOSTANDARD LVCMOS33 [get_ports {z_in[2]}]
set_property PACKAGE_PIN W17 [get_ports {z_in[3]}]
set_property IOSTANDARD LVCMOS33 [get_ports {z_in[3]}]

## Sound Select Switches (SW4-SW6)
set_property PACKAGE_PIN W15 [get_ports {sound_sel[0]}]
set_property IOSTANDARD LVCMOS33 [get_ports {sound_sel[0]}]
set_property PACKAGE_PIN V15 [get_ports {sound_sel[1]}]
set_property IOSTANDARD LVCMOS33 [get_ports {sound_sel[1]}]
set_property PACKAGE_PIN W14 [get_ports {sound_sel[2]}]
set_property IOSTANDARD LVCMOS33 [get_ports {sound_sel[2]}]

## Pitch Select Switches (SW14-SW15)
set_property PACKAGE_PIN U1 [get_ports {pitch_sel[0]}]
set_property IOSTANDARD LVCMOS33 [get_ports {pitch_sel[0]}]
set_property PACKAGE_PIN T1 [get_ports {pitch_sel[1]}]
set_property IOSTANDARD LVCMOS33 [get_ports {pitch_sel[1]}]

## PWM Audio Output (PMOD JA pin 1)
set_property PACKAGE_PIN J1 [get_ports pwm_out]
set_property IOSTANDARD LVCMOS33 [get_ports pwm_out]

## UART TX (directly accessible on Basys 3 USB-UART bridge)
set_property PACKAGE_PIN A18 [get_ports uart_tx]
set_property IOSTANDARD LVCMOS33 [get_ports uart_tx]

## LEDs
set_property PACKAGE_PIN U16 [get_ports {led[0]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[0]}]
set_property PACKAGE_PIN E19 [get_ports {led[1]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[1]}]
set_property PACKAGE_PIN U19 [get_ports {led[2]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[2]}]
set_property PACKAGE_PIN V19 [get_ports {led[3]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[3]}]
set_property PACKAGE_PIN W18 [get_ports {led[4]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[4]}]
set_property PACKAGE_PIN U15 [get_ports {led[5]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[5]}]
set_property PACKAGE_PIN U14 [get_ports {led[6]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[6]}]
set_property PACKAGE_PIN V14 [get_ports {led[7]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[7]}]
set_property PACKAGE_PIN V13 [get_ports {led[8]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[8]}]
set_property PACKAGE_PIN V3 [get_ports {led[9]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[9]}]
set_property PACKAGE_PIN W3 [get_ports {led[10]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[10]}]
set_property PACKAGE_PIN U3 [get_ports {led[11]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[11]}]
set_property PACKAGE_PIN P3 [get_ports {led[12]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[12]}]
set_property PACKAGE_PIN N3 [get_ports {led[13]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[13]}]
set_property PACKAGE_PIN P1 [get_ports {led[14]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[14]}]
set_property PACKAGE_PIN L1 [get_ports {led[15]}]
set_property IOSTANDARD LVCMOS33 [get_ports {led[15]}]
