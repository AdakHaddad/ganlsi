# ==============================================================================
# Audio Synthesizer GAN - Full Build Script (Batch Mode)
# Runs synthesis, implementation, and generates bitstream
#
# Usage: vivado -mode batch -source setup_audio_gan.tcl -source build_audio_gan.tcl
# ==============================================================================

puts "============================================================"
puts "BUILDING AUDIO SYNTHESIZER GAN"
puts "============================================================"

# Synthesis
puts "\n--- Running Synthesis ---"
launch_runs synth_1 -jobs 4
wait_on_run synth_1
if {[get_property STATUS [get_runs synth_1]] != "synth_design Complete!"} {
    puts "ERROR: Synthesis failed!"
    exit 1
}
puts "Synthesis complete."

# Implementation
puts "\n--- Running Implementation ---"
launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1
if {[get_property STATUS [get_runs impl_1]] != "write_bitstream Complete!"} {
    puts "ERROR: Implementation failed!"
    exit 1
}
puts "Implementation complete."

# Report
puts "\n--- Generating Reports ---"
open_run impl_1
report_utilization -file audio_gan_utilization.rpt
report_timing_summary -file audio_gan_timing.rpt
report_power -file audio_gan_power.rpt

puts "\n============================================================"
puts "BUILD COMPLETE"
puts "Bitstream: [get_property DIRECTORY [get_runs impl_1]]/audio_gan_top.bit"
puts "============================================================"
