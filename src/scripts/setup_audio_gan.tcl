# ==============================================================================
# Audio Synthesizer GAN - Vivado Project Setup
# Creates project and adds all source files
#
# Usage: vivado -mode batch -source setup_audio_gan.tcl
# ==============================================================================

set project_name "audio_gan_fpga"
set project_dir  "./vivado_project_audio"
set part         "xc7a35tcpg236-1"

# Create project
create_project $project_name $project_dir -part $part -force

# Add RTL sources
add_files [list \
    ../rtl/audio_gan_top.v \
    ../rtl/audio_waveform_generator.v \
    ../rtl/sigmoid_lut.v \
    ../rtl/pwm_dac.v \
    ../rtl/uart.v \
]

# Add weight files
add_files [list \
    ../weights/audio_w_g2.mem \
    ../weights/audio_b_g2.mem \
    ../weights/audio_w_g3.mem \
    ../weights/audio_b_g3.mem \
]

# Add constraints
add_files -fileset constrs_1 ../constraints/audio_basys3.xdc

# Add testbench
add_files -fileset sim_1 ../tb/audio_gan_tb.v

# Set top module
set_property top audio_gan_top [current_fileset]
set_property top audio_gan_tb [get_filesets sim_1]

# Set target language
set_property target_language Verilog [current_project]

puts "============================================================"
puts "Audio Synthesizer GAN project created: $project_name"
puts "Top module: audio_gan_top"
puts "Part: $part"
puts "============================================================"
