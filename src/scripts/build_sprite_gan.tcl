# ==============================================================================
# Sprite GAN - Full Build Script (Batch Mode)
# Runs synthesis, implementation, and generates bitstream
#
# Usage: In Vivado Tcl Console (after running setup_sprite_gan.tcl):
#   source build_sprite_gan.tcl
#
# Or from command line:
#   vivado -mode batch -source setup_sprite_gan.tcl -source build_sprite_gan.tcl
# ==============================================================================

puts "============================================================"
puts "BUILDING SPRITE GAN"
puts "============================================================"

# Step 1: Synthesis
puts "\n[STEP 1/3] Running Synthesis..."
reset_run synth_1
launch_runs synth_1 -jobs 4
wait_on_run synth_1

# Check synthesis status
if {[get_property STATUS [get_runs synth_1]] != "synth_design Complete!"} {
    puts "ERROR: Synthesis failed!"
    puts "Status: [get_property STATUS [get_runs synth_1]]"
    return
}
puts "  Synthesis PASSED"

# Print utilization
open_run synth_1
report_utilization -file "utilization_synth.rpt"
puts "\n  Post-Synthesis Utilization:"
puts "  [report_utilization -return_string -hierarchical -hierarchical_depth 1]"

# Step 2: Implementation
puts "\n[STEP 2/3] Running Implementation..."
launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1

if {[get_property STATUS [get_runs impl_1]] != "write_bitstream Complete!"} {
    puts "ERROR: Implementation failed!"
    puts "Status: [get_property STATUS [get_runs impl_1]]"
    return
}
puts "  Implementation PASSED"

# Step 3: Reports
puts "\n[STEP 3/3] Generating Reports..."
open_run impl_1
report_utilization -file "utilization_impl.rpt"
report_timing_summary -file "timing_impl.rpt"
report_power -file "power_impl.rpt"

# Check timing
set wns [get_property STATS.WNS [get_runs impl_1]]
set tns [get_property STATS.TNS [get_runs impl_1]]
puts "  WNS (Worst Negative Slack): ${wns} ns"
puts "  TNS (Total Negative Slack):  ${tns} ns"

if {$wns < 0} {
    puts "  WARNING: Timing not met! Consider reducing clock frequency."
} else {
    puts "  Timing PASSED"
}

puts "\n============================================================"
puts "BUILD COMPLETE"
puts "============================================================"
puts ""
puts "Bitstream: [get_property DIRECTORY [get_runs impl_1]]/sprite_gan_top.bit"
puts ""
puts "To program FPGA:"
puts "  open_hw_manager"
puts "  connect_hw_server -allow_non_jtag"
puts "  open_hw_target"
puts "  set_property PROGRAM.FILE {sprite_gan_top.bit} [get_hw_devices xc7a35t_0]"
puts "  program_hw_device [get_hw_devices xc7a35t_0]"
puts "============================================================"
