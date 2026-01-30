//==============================================================================
// GAN Testbench - Verilog-2001
// Verification against Python Golden Model
// 29th LSI Design Contest Level 4
//==============================================================================

`timescale 1ns/1ps

module gan_tb;

    //--------------------------------------------------------------------------
    // Parameters
    //--------------------------------------------------------------------------
    parameter DATA_WIDTH = 16;
    parameter FRAC_BITS = 8;
    parameter CLK_PERIOD = 10;  // 100 MHz

    //--------------------------------------------------------------------------
    // Signals
    //--------------------------------------------------------------------------
    reg clk;
    reg rst_n;

    // Generator signals
    reg g_start;
    reg signed [15:0] g_z0, g_z1;
    wire signed [15:0] g_x0, g_x1, g_x2, g_x3, g_x4, g_x5, g_x6, g_x7, g_x8;
    wire g_done;
    wire signed [15:0] g_hz2_0, g_hz2_1, g_hz2_2;
    wire signed [15:0] g_ha2_0, g_ha2_1, g_ha2_2;
    wire signed [15:0] g_oz3_0, g_oz3_1, g_oz3_2, g_oz3_3, g_oz3_4;
    wire signed [15:0] g_oz3_5, g_oz3_6, g_oz3_7, g_oz3_8;

    // Discriminator signals
    reg d_start;
    reg signed [15:0] d_x0, d_x1, d_x2, d_x3, d_x4, d_x5, d_x6, d_x7, d_x8;
    wire signed [15:0] d_y;
    wire d_done;
    wire signed [15:0] d_z2_0, d_z2_1, d_z2_2;
    wire signed [15:0] d_a2_0, d_a2_1, d_a2_2;
    wire signed [15:0] d_z3;

    //--------------------------------------------------------------------------
    // Clock Generation
    //--------------------------------------------------------------------------
    initial begin
        clk = 0;
        forever #(CLK_PERIOD/2) clk = ~clk;
    end

    //--------------------------------------------------------------------------
    // DUT - Generator
    //--------------------------------------------------------------------------
    generator u_generator (
        .clk(clk),
        .rst_n(rst_n),
        .start(g_start),
        .z0(g_z0),
        .z1(g_z1),
        .x0(g_x0), .x1(g_x1), .x2(g_x2),
        .x3(g_x3), .x4(g_x4), .x5(g_x5),
        .x6(g_x6), .x7(g_x7), .x8(g_x8),
        .done(g_done),
        .hz2_0(g_hz2_0), .hz2_1(g_hz2_1), .hz2_2(g_hz2_2),
        .ha2_0(g_ha2_0), .ha2_1(g_ha2_1), .ha2_2(g_ha2_2),
        .oz3_0(g_oz3_0), .oz3_1(g_oz3_1), .oz3_2(g_oz3_2),
        .oz3_3(g_oz3_3), .oz3_4(g_oz3_4), .oz3_5(g_oz3_5),
        .oz3_6(g_oz3_6), .oz3_7(g_oz3_7), .oz3_8(g_oz3_8)
    );

    //--------------------------------------------------------------------------
    // DUT - Discriminator
    //--------------------------------------------------------------------------
    discriminator u_discriminator (
        .clk(clk),
        .rst_n(rst_n),
        .start(d_start),
        .x0(d_x0), .x1(d_x1), .x2(d_x2),
        .x3(d_x3), .x4(d_x4), .x5(d_x5),
        .x6(d_x6), .x7(d_x7), .x8(d_x8),
        .y(d_y),
        .done(d_done),
        .z2_0(d_z2_0), .z2_1(d_z2_1), .z2_2(d_z2_2),
        .a2_0(d_a2_0), .a2_1(d_a2_1), .a2_2(d_a2_2),
        .z3(d_z3)
    );

    //--------------------------------------------------------------------------
    // Test Stimulus
    //--------------------------------------------------------------------------
    initial begin
        // Initialize
        rst_n = 0;
        g_start = 0;
        d_start = 0;
        g_z0 = 0; g_z1 = 0;
        d_x0 = 0; d_x1 = 0; d_x2 = 0;
        d_x3 = 0; d_x4 = 0; d_x5 = 0;
        d_x6 = 0; d_x7 = 0; d_x8 = 0;

        // Reset
        #(CLK_PERIOD * 5);
        rst_n = 1;
        #(CLK_PERIOD * 5);

        $display("==================================================");
        $display("GAN TESTBENCH - Hardware Verification");
        $display("==================================================");

        //----------------------------------------------------------------------
        // Test 1: Discriminator Forward Pass with Real Image
        //----------------------------------------------------------------------
        $display("");
        $display("--- Test 1: Discriminator on Real Image (Cross) ---");

        // Real image: cross pattern (0,1,0,1,1,1,0,1,0) in Q8.8
        d_x0 = 16'sd0;
        d_x1 = 16'sd256;
        d_x2 = 16'sd0;
        d_x3 = 16'sd256;
        d_x4 = 16'sd256;
        d_x5 = 16'sd256;
        d_x6 = 16'sd0;
        d_x7 = 16'sd256;
        d_x8 = 16'sd0;

        $display("Input (Q8.8): %d %d %d %d %d %d %d %d %d",
                 d_x0, d_x1, d_x2, d_x3, d_x4, d_x5, d_x6, d_x7, d_x8);

        // Start discriminator
        @(posedge clk);
        d_start = 1;
        @(posedge clk);
        d_start = 0;

        // Wait for done
        wait(d_done);
        @(posedge clk);

        $display("Hidden z2 (Q8.8): %d, %d, %d", d_z2_0, d_z2_1, d_z2_2);
        $display("Hidden a2 (Q8.8): %d, %d, %d", d_a2_0, d_a2_1, d_a2_2);
        $display("Output z3 (Q8.8): %d", d_z3);
        $display("Output y  (Q8.8): %d (= %f)", d_y, $itor(d_y) / 256.0);

        $display("Expected (Python Golden):");
        $display("  z2: ~44, ~52, ~-13");
        $display("  a2: ~44, ~52, ~0");
        $display("  z3: ~-5");
        $display("  y:  ~127 (0.496)");

        //----------------------------------------------------------------------
        // Test 2: Generator Forward Pass
        //----------------------------------------------------------------------
        $display("");
        $display("--- Test 2: Generator with z=[0.5, 0.5] ---");

        // Latent vector: [0.5, 0.5] in Q8.8 = [128, 128]
        g_z0 = 16'sd128;
        g_z1 = 16'sd128;

        $display("Latent input (Q8.8): %d, %d", g_z0, g_z1);

        // Start generator
        @(posedge clk);
        g_start = 1;
        @(posedge clk);
        g_start = 0;

        // Wait for done
        wait(g_done);
        @(posedge clk);

        $display("Hidden z2: %d, %d, %d", g_hz2_0, g_hz2_1, g_hz2_2);
        $display("Hidden a2: %d, %d, %d", g_ha2_0, g_ha2_1, g_ha2_2);
        $display("Output (Q8.8):");
        $display("  x0 = %d (= %f)", g_x0, $itor(g_x0) / 256.0);
        $display("  x1 = %d (= %f)", g_x1, $itor(g_x1) / 256.0);
        $display("  x2 = %d (= %f)", g_x2, $itor(g_x2) / 256.0);
        $display("  x3 = %d (= %f)", g_x3, $itor(g_x3) / 256.0);
        $display("  x4 = %d (= %f)", g_x4, $itor(g_x4) / 256.0);
        $display("  x5 = %d (= %f)", g_x5, $itor(g_x5) / 256.0);
        $display("  x6 = %d (= %f)", g_x6, $itor(g_x6) / 256.0);
        $display("  x7 = %d (= %f)", g_x7, $itor(g_x7) / 256.0);
        $display("  x8 = %d (= %f)", g_x8, $itor(g_x8) / 256.0);

        $display("Expected (Python Golden): ~128 for all (around 0.5)");

        //----------------------------------------------------------------------
        // Test 3: Full GAN Forward Pass
        //----------------------------------------------------------------------
        $display("");
        $display("--- Test 3: GAN Forward (Generate + Discriminate) ---");

        // Use generator output as discriminator input
        d_x0 = g_x0; d_x1 = g_x1; d_x2 = g_x2;
        d_x3 = g_x3; d_x4 = g_x4; d_x5 = g_x5;
        d_x6 = g_x6; d_x7 = g_x7; d_x8 = g_x8;

        @(posedge clk);
        d_start = 1;
        @(posedge clk);
        d_start = 0;

        wait(d_done);
        @(posedge clk);

        $display("D(G(z)) = %d (= %f)", d_y, $itor(d_y) / 256.0);
        $display("Expected: ~128 (0.5) - untrained generator produces noise");

        //----------------------------------------------------------------------
        // Summary
        //----------------------------------------------------------------------
        $display("");
        $display("==================================================");
        $display("TESTBENCH COMPLETE");
        $display("==================================================");

        #(CLK_PERIOD * 10);
        $finish;
    end

    //--------------------------------------------------------------------------
    // Timeout
    //--------------------------------------------------------------------------
    initial begin
        #(CLK_PERIOD * 10000);
        $display("ERROR: Testbench timeout!");
        $finish;
    end

endmodule
