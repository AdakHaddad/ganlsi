# ==============================================================================
# Vivado Project Creation Script for GAN FPGA Implementation
# Target: Basys 3 (Artix-7 XC7A35T-1CPG236C)
# 29th LSI Design Contest - Level 4
# ==============================================================================

# Set project name and directory
set project_name "gan_ann_fpga"

# Get the directory where this script is located
set script_dir [file dirname [file normalize [info script]]]
set base_dir [file dirname $script_dir]

set project_dir "$script_dir/vivado_project"
set src_dir "$base_dir/rtl"
set tb_dir "$base_dir/tb"
set constraints_dir "$base_dir/constraints"
set ann_dir "[file dirname $base_dir]/ANN/rtl"

puts "Script directory: $script_dir"
puts "Source directory: $src_dir"
puts "ANN directory: $ann_dir"
puts "Looking for files..."

# Create project
create_project $project_name $project_dir -part xc7a35tcpg236-1 -force

# Set project properties
set_property target_language Verilog [current_project]
set_property simulator_language Mixed [current_project]

# Add RTL source files (GAN modules)
add_files -norecurse [glob $src_dir/*.v]

# Add ANN accelerator (from previous year project)
add_files -norecurse $ann_dir/axis_ann.v

# Add constraints
add_files -fileset constrs_1 -norecurse $constraints_dir/basys3.xdc

# Add testbench files (Verilog)
add_files -fileset sim_1 -norecurse [glob $tb_dir/*.v]

# Set top module
set_property top gan_ann_top [current_fileset]
set_property top gan_ann_tb [get_filesets sim_1]

# Update compile order
update_compile_order -fileset sources_1
update_compile_order -fileset sim_1

# Run synthesis
puts "Starting synthesis..."
launch_runs synth_1 -jobs 4
wait_on_run synth_1

# Check synthesis results
if {[get_property PROGRESS [get_runs synth_1]] != "100%"} {
    puts "ERROR: Synthesis failed!"
    exit 1
}

# Get utilization report
open_run synth_1
report_utilization -file $project_dir/utilization_synth.rpt
report_timing_summary -file $project_dir/timing_synth.rpt

puts "Synthesis complete!"
puts "Utilization report: $project_dir/utilization_synth.rpt"

# Run implementation
puts "Starting implementation..."
launch_runs impl_1 -jobs 4
wait_on_run impl_1

# Check implementation results
if {[get_property PROGRESS [get_runs impl_1]] != "100%"} {
    puts "ERROR: Implementation failed!"
    exit 1
}

# Generate bitstream
puts "Generating bitstream..."
launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1

# Final reports
open_run impl_1
report_utilization -file $project_dir/utilization_impl.rpt
report_timing_summary -file $project_dir/timing_impl.rpt
report_power -file $project_dir/power.rpt

puts "=============================================="
puts "BUILD COMPLETE!"
puts "=============================================="
puts "Bitstream: $project_dir/$project_name.runs/impl_1/gan_ann_top.bit"
puts "Utilization: $project_dir/utilization_impl.rpt"
puts "Timing: $project_dir/timing_impl.rpt"
puts "Power: $project_dir/power.rpt"
puts "=============================================="
