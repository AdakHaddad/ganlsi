# ==============================================================================
# Sprite GAN - Vivado Project Setup Script
# 8x8 Pixel Art Generator on Basys 3 (Artix-7)
# 29th LSI Design Contest
#
# Usage: In Vivado Tcl Console:
#   cd C:/Users/LENOVO/Documents/ganlsi/src/scripts
#   source setup_sprite_gan.tcl
# ==============================================================================

# Project paths
set project_name "sprite_gan"
set project_dir  "C:/Users/LENOVO/Documents/ganlsi/src/scripts/sprite_gan_project"
set rtl_dir      "C:/Users/LENOVO/Documents/ganlsi/src/rtl"
set tb_dir       "C:/Users/LENOVO/Documents/ganlsi/src/tb"
set constr_dir   "C:/Users/LENOVO/Documents/ganlsi/src/constraints"
set weights_dir  "C:/Users/LENOVO/Documents/ganlsi/src/weights"
set part         "xc7a35tcpg236-1"

# ==============================================================================
# CREATE PROJECT
# ==============================================================================
puts "============================================================"
puts "Creating Sprite GAN Vivado Project"
puts "============================================================"

# Remove old project if exists
if {[file exists $project_dir]} {
    puts "Removing existing project directory..."
    file delete -force $project_dir
}

create_project $project_name $project_dir -part $part -force
set_property target_language Verilog [current_project]

# ==============================================================================
# ADD RTL SOURCES
# ==============================================================================
puts "\nAdding RTL source files..."

add_files -norecurse [list \
    "$rtl_dir/sprite_generator.v" \
    "$rtl_dir/sprite_discriminator.v" \
    "$rtl_dir/sprite_gan_top.v" \
    "$rtl_dir/sigmoid_lut.v" \
    "$rtl_dir/uart.v" \
]

# Set top module
set_property top sprite_gan_top [current_fileset]

puts "  Added 5 RTL files"
puts "  Top module: sprite_gan_top"

# ==============================================================================
# ADD WEIGHT .MEM FILES
# ==============================================================================
puts "\nAdding weight memory files..."

# Copy .mem files to project directory for synthesis/simulation access
file mkdir "$project_dir/$project_name.srcs/sources_1/mem"
set mem_dest "$project_dir/$project_name.srcs/sources_1/mem"

set mem_files [list \
    "sprite_w_g2.mem" \
    "sprite_b_g2.mem" \
    "sprite_w_g3.mem" \
    "sprite_b_g3.mem" \
    "sprite_w_d2.mem" \
    "sprite_b_d2.mem" \
    "sprite_w_d3.mem" \
    "sprite_b_d3.mem" \
]

foreach f $mem_files {
    file copy -force "$weights_dir/$f" "$mem_dest/$f"
    puts "  Copied $f"
}

# Add .mem files to project as data files
add_files -norecurse [glob -directory $mem_dest *.mem]
set_property file_type {Memory File} [get_files -of_objects [get_filesets sources_1] *.mem]

puts "  All weight files added to project"

# ==============================================================================
# ADD CONSTRAINTS
# ==============================================================================
puts "\nAdding constraints file..."

add_files -fileset constrs_1 -norecurse "$constr_dir/sprite_basys3.xdc"
puts "  Added sprite_basys3.xdc"

# ==============================================================================
# ADD TESTBENCH (Simulation)
# ==============================================================================
puts "\nAdding testbench..."

set_property SOURCE_SET sources_1 [get_filesets sim_1]
add_files -fileset sim_1 -norecurse "$tb_dir/sprite_gan_tb.v"
set_property top sprite_gan_tb [get_filesets sim_1]

# Copy .mem files to simulation directory too
file mkdir "$project_dir/$project_name.sim/sim_1/behav/xsim"
set sim_dest "$project_dir/$project_name.sim/sim_1/behav/xsim"

foreach f $mem_files {
    file copy -force "$weights_dir/$f" "$sim_dest/$f"
}

puts "  Added sprite_gan_tb.v"
puts "  Copied .mem files to simulation directory"

# ==============================================================================
# PROJECT SETTINGS
# ==============================================================================
puts "\nConfiguring project settings..."

# Synthesis settings
set_property strategy Flow_PerfOptimized_high [get_runs synth_1]
set_property STEPS.SYNTH_DESIGN.ARGS.RETIMING true [get_runs synth_1]

# Implementation settings
set_property strategy Performance_Auto [get_runs impl_1]

# Generate bitstream settings
set_property STEPS.WRITE_BITSTREAM.ARGS.BIN_FILE true [get_runs impl_1]

puts "  Strategy: Performance optimized"
puts "  Retiming: enabled"
puts "  Binary bitstream: enabled"

# ==============================================================================
# SUMMARY
# ==============================================================================
puts "\n============================================================"
puts "PROJECT SETUP COMPLETE"
puts "============================================================"
puts ""
puts "Project: $project_dir/${project_name}.xpr"
puts "Part:    $part (Basys 3)"
puts "Top:     sprite_gan_top"
puts ""
puts "Source files:"
puts "  RTL:     sprite_generator.v, sprite_discriminator.v,"
puts "           sprite_gan_top.v, sigmoid_lut.v, uart.v"
puts "  Weights: 8 x .mem files (loaded via \$readmemh)"
puts "  Constr:  sprite_basys3.xdc"
puts "  TB:      sprite_gan_tb.v"
puts ""
puts "Next steps:"
puts "  1. Run Simulation:    launch_simulation"
puts "  2. Run Synthesis:     launch_runs synth_1 -jobs 4"
puts "  3. Run Implementation: launch_runs impl_1 -to_step write_bitstream -jobs 4"
puts "  4. Program FPGA:      open_hw_manager; connect_hw_server; program_hw_device"
puts ""
puts "Quick build (all at once):"
puts "  launch_runs impl_1 -to_step write_bitstream -jobs 4"
puts "  wait_on_run impl_1"
puts "============================================================"

# Update compile order
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1
