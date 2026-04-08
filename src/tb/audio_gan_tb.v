//==============================================================================
// Audio Synthesizer GAN Testbench
// Verifies neural waveform generation, PWM output, and UART streaming
// Real-Time Neural Audio Synthesis on FPGA
// 29th LSI Design Contest - Level 4 (Advanced)
//==============================================================================

`timescale 1ns/1ps

module audio_gan_tb;

    parameter DATA_WIDTH = 16;
    parameter FRAC_BITS  = 8;
    parameter N_SAMPLES  = 64;
    parameter CLK_PERIOD = 10; // 100 MHz

    //--------------------------------------------------------------------------
    // Signals
    //--------------------------------------------------------------------------
    reg         clk;
    reg         rst;
    reg  [3:0]  z_in;
    reg  [2:0]  sound_sel;
    reg  [1:0]  pitch_sel;
    reg         btn_gen;
    wire        uart_tx;
    wire        pwm_out;
    wire [15:0] led;

    //--------------------------------------------------------------------------
    // DUT
    //--------------------------------------------------------------------------
    audio_gan_top #(
        .DATA_WIDTH (DATA_WIDTH),
        .FRAC_BITS  (FRAC_BITS),
        .G_INPUT    (4),
        .N_SAMPLES  (N_SAMPLES)
    ) dut (
        .clk        (clk),
        .rst        (rst),
        .z_in       (z_in),
        .sound_sel  (sound_sel),
        .pitch_sel  (pitch_sel),
        .btn_gen    (btn_gen),
        .uart_tx    (uart_tx),
        .pwm_out    (pwm_out),
        .led        (led)
    );

    //--------------------------------------------------------------------------
    // Clock
    //--------------------------------------------------------------------------
    initial clk = 0;
    always #(CLK_PERIOD/2) clk = ~clk;

    //--------------------------------------------------------------------------
    // Waveform display utilities
    //--------------------------------------------------------------------------
    integer i = 0;
    real    sample_f;
    real    sample_min, sample_max, sample_sum;

    task display_generated_waveform;
        input [2:0] snd_sel;
        input [3:0] z_val;
        begin
            sample_min = 1.0;
            sample_max = 0.0;
            sample_sum = 0.0;

            $display("\n--- Generated Waveform (timbre=%0d, z=%b) ---", snd_sel, z_val);
            $display("  Sample | Hex    | Float  | Waveform");
            $display("  -------+--------+--------+----------------------------------");

            for (i = 0; i < N_SAMPLES; i = i + 1) begin
                sample_f = $signed(dut.sample_buf[i]) / 256.0;
                if (sample_f < sample_min) sample_min = sample_f;
                if (sample_f > sample_max) sample_max = sample_f;
                sample_sum = sample_sum + sample_f;

                $display("  [%2d]   | %04X   | %0.4f |",
                         i,
                         dut.sample_buf[i] & 16'hFFFF,
                         sample_f);
            end

            $display("  -------+--------+--------+----------------------------------");
            $display("  Min=%0.4f  Max=%0.4f  Mean=%0.4f  Range=%0.4f",
                     sample_min, sample_max,
                     sample_sum / N_SAMPLES,
                     sample_max - sample_min);
            $display("---");
        end
    endtask

    //--------------------------------------------------------------------------
    // Timbre names for display
    //--------------------------------------------------------------------------
    reg [63:0] timbre_names [0:7];
    initial begin
        timbre_names[0] = "sine    ";
        timbre_names[1] = "sawtooth";
        timbre_names[2] = "square  ";
        timbre_names[3] = "triangle";
        timbre_names[4] = "kick    ";
        timbre_names[5] = "snare   ";
        timbre_names[6] = "bass    ";
        timbre_names[7] = "pluck   ";
    end

    //--------------------------------------------------------------------------
    // Generation latency measurement
    //--------------------------------------------------------------------------
    integer gen_start_time = 0;
    integer gen_end_time = 0;
    integer infer_end_time = 0;

    //--------------------------------------------------------------------------
    // Test sequence
    //--------------------------------------------------------------------------
    initial begin
        $dumpfile("audio_gan_tb.vcd");
        $dumpvars(0, audio_gan_tb);

        // Initialize
        rst       = 1;
        z_in      = 4'b0101;
        sound_sel = 3'd0;
        pitch_sel = 2'b01;
        btn_gen   = 0;

        // Reset
        #100;
        rst = 0;

        //==================================================================
        // TEST 1: Auto-generate on boot (sine)
        //==================================================================
        $display("\n========================================");
        $display("TEST 1: Auto-generate on boot");
        $display("  Timbre: %0s (bank 0)", timbre_names[0]);
        $display("  Latent: z = %b", z_in);
        $display("========================================");
        gen_start_time = $time;
        wait(dut.gen_done == 1'b1);
        infer_end_time = $time;
        wait(led[15:12] == 4'b1000);
        gen_end_time = $time;
        $display("  Inference latency:  %0d ns (%0d cycles)",
                 infer_end_time - gen_start_time,
                 (infer_end_time - gen_start_time) / CLK_PERIOD);
        $display("  Total cycle (UART): %0d ns (%0d cycles)",
                 gen_end_time - gen_start_time,
                 (gen_end_time - gen_start_time) / CLK_PERIOD);
        #100;
        display_generated_waveform(sound_sel, z_in);

        //==================================================================
        // TEST 2: Switch to sawtooth
        //==================================================================
        $display("\n========================================");
        $display("TEST 2: Timbre change -> sawtooth");
        $display("========================================");
        sound_sel = 3'd1;
        gen_start_time = $time;
        #200;
        wait(led[15:12] == 4'b1000);
        gen_end_time = $time;
        $display("  Generation latency: %0d ns (%0d cycles)",
                 gen_end_time - gen_start_time,
                 (gen_end_time - gen_start_time) / CLK_PERIOD);
        #100;
        display_generated_waveform(sound_sel, z_in);

        //==================================================================
        // TEST 3: Square wave with different latent vector
        //==================================================================
        $display("\n========================================");
        $display("TEST 3: Square wave, z=1010");
        $display("========================================");
        sound_sel = 3'd2;
        z_in      = 4'b1010;
        gen_start_time = $time;
        #200;
        wait(led[15:12] == 4'b1000);
        gen_end_time = $time;
        $display("  Generation latency: %0d ns (%0d cycles)",
                 gen_end_time - gen_start_time,
                 (gen_end_time - gen_start_time) / CLK_PERIOD);
        #100;
        display_generated_waveform(sound_sel, z_in);

        //==================================================================
        // TEST 4: Kick drum at high pitch
        //==================================================================
        $display("\n========================================");
        $display("TEST 4: Kick drum, 1kHz pitch");
        $display("========================================");
        sound_sel = 3'd4;
        pitch_sel = 2'b11;
        z_in      = 4'b0101;
        gen_start_time = $time;
        #200;
        wait(led[15:12] == 4'b1000);
        gen_end_time = $time;
        $display("  Generation latency: %0d ns (%0d cycles)",
                 gen_end_time - gen_start_time,
                 (gen_end_time - gen_start_time) / CLK_PERIOD);
        #100;
        display_generated_waveform(sound_sel, z_in);

        //==================================================================
        // TEST 5: Sweep all 8 timbres
        //==================================================================
        $display("\n========================================");
        $display("TEST 5: All 8 timbres sweep");
        $display("========================================");
        z_in = 4'b0101;
        for (i = 0; i < 8; i = i + 1) begin
            sound_sel = i[2:0];
            #200;
            wait(led[15:12] == 4'b1000);
            #100;
            $display("  Timbre %0d (%0s): sample[0]=%04X sample[31]=%04X sample[63]=%04X",
                     i, timbre_names[i],
                     dut.sample_buf[0] & 16'hFFFF,
                     dut.sample_buf[31] & 16'hFFFF,
                     dut.sample_buf[63] & 16'hFFFF);
        end

        // Let PWM run briefly
        $display("\nPWM output running for 500us...");
        #500_000;

        $display("\n========================================");
        $display("ALL TESTS COMPLETE");
        $display("========================================");
        $finish;
    end

    // Timeout watchdog
    initial begin
        #200_000_000;
        $display("ERROR: Testbench timeout!");
        $finish;
    end

endmodule
