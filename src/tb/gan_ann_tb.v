//==============================================================================
// GAN-ANN System Testbench - Verilog-2001
// Comprehensive verification of GAN training system
// 29th LSI Design Contest - Level 4
//==============================================================================

`timescale 1ns/1ps

module gan_ann_tb;

    //--------------------------------------------------------------------------
    // Parameters
    //--------------------------------------------------------------------------
    parameter DATA_WIDTH = 16;
    parameter FRAC_BITS = 10;
    parameter CLK_PERIOD = 10;  // 100 MHz

    //--------------------------------------------------------------------------
    // Test Signals
    //--------------------------------------------------------------------------
    reg clk;
    reg rst_n;

    // Button inputs
    reg btn_train;
    reg btn_generate;
    reg btn_reset;
    reg btn_mode;

    // UART
    reg uart_rx;
    wire uart_tx;

    // LED outputs
    wire [15:0] led;

    // 7-segment
    wire [6:0] seg;
    wire [3:0] an;

    // VGA
    wire vga_hsync, vga_vsync;
    wire [3:0] vga_r, vga_g, vga_b;

    //--------------------------------------------------------------------------
    // Clock Generation
    //--------------------------------------------------------------------------
    initial begin
        clk = 0;
        forever #(CLK_PERIOD/2) clk = ~clk;
    end

    //--------------------------------------------------------------------------
    // DUT Instantiation
    //--------------------------------------------------------------------------
    gan_ann_top u_dut (
        .clk(clk),
        .rst_n(rst_n),
        .btn_train(btn_train),
        .btn_generate(btn_generate),
        .btn_reset(btn_reset),
        .btn_mode(btn_mode),
        .uart_rx(uart_rx),
        .uart_tx(uart_tx),
        .led(led),
        .seg(seg),
        .an(an),
        .vga_hsync(vga_hsync),
        .vga_vsync(vga_vsync),
        .vga_r(vga_r),
        .vga_g(vga_g),
        .vga_b(vga_b)
    );

    //--------------------------------------------------------------------------
    // Test Stimulus
    //--------------------------------------------------------------------------
    initial begin
        // Initialize
        rst_n = 0;
        btn_train = 0;
        btn_generate = 0;
        btn_reset = 0;
        btn_mode = 0;
        uart_rx = 1;  // UART idle

        $display("==================================================");
        $display("GAN-ANN TESTBENCH - Hardware Verification");
        $display("29th LSI Design Contest - Level 4");
        $display("==================================================");

        // Reset sequence
        #(CLK_PERIOD * 10);
        rst_n = 1;
        #(CLK_PERIOD * 10);

        $display("");
        $display("--- Test 1: Reset Weights ---");
        // Press reset button
        @(posedge clk);
        btn_reset = 1;
        #(CLK_PERIOD * 5);
        btn_reset = 0;
        #(CLK_PERIOD * 10);
        $display("Weights reset complete");
        $display("LED Status: %b", led);

        //----------------------------------------------------------------------
        // Test 2: Single Training Iteration
        //----------------------------------------------------------------------
        $display("");
        $display("--- Test 2: Single Training Iteration ---");

        // Press train button
        @(posedge clk);
        btn_train = 1;
        #(CLK_PERIOD * 5);
        btn_train = 0;

        // Wait for training to start
        wait(led[15:12] != 4'd0);  // State != IDLE
        $display("Training started, State: %d", led[15:12]);

        // Wait for training iteration to complete
        wait(led[15:12] == 4'd0);  // Back to IDLE
        #(CLK_PERIOD * 10);

        $display("Training iteration complete");
        $display("Epoch count: %d", led[7:0]);
        $display("Training complete flag: %b", led[11]);
        $display("Controller busy: %b", led[10]);

        //----------------------------------------------------------------------
        // Test 3: Generate Image
        //----------------------------------------------------------------------
        $display("");
        $display("--- Test 3: Generate Image ---");

        // Press generate button
        @(posedge clk);
        btn_generate = 1;
        #(CLK_PERIOD * 5);
        btn_generate = 0;

        // Wait for generation to start
        wait(led[15:12] != 4'd0);
        $display("Generation started, State: %d", led[15:12]);

        // Wait for generation to complete
        wait(led[15:12] == 4'd0);
        #(CLK_PERIOD * 10);

        $display("Generation complete");
        $display("LED Status: %b", led);

        //----------------------------------------------------------------------
        // Test 4: Multiple Training Epochs
        //----------------------------------------------------------------------
        $display("");
        $display("--- Test 4: Multiple Training Epochs (10) ---");

        repeat(10) begin
            @(posedge clk);
            btn_train = 1;
            #(CLK_PERIOD * 5);
            btn_train = 0;

            // Wait for iteration to complete
            wait(led[15:12] != 4'd0);
            wait(led[15:12] == 4'd0);
            #(CLK_PERIOD * 5);

            $display("Epoch %d complete", led[7:0]);
        end

        $display("10 epochs complete");
        $display("Final epoch count: %d", led[7:0]);

        //----------------------------------------------------------------------
        // Test 5: Generate After Training
        //----------------------------------------------------------------------
        $display("");
        $display("--- Test 5: Generate After Training ---");

        @(posedge clk);
        btn_generate = 1;
        #(CLK_PERIOD * 5);
        btn_generate = 0;

        wait(led[15:12] != 4'd0);
        wait(led[15:12] == 4'd0);
        #(CLK_PERIOD * 10);

        $display("Post-training generation complete");

        //----------------------------------------------------------------------
        // Summary
        //----------------------------------------------------------------------
        $display("");
        $display("==================================================");
        $display("TESTBENCH COMPLETE");
        $display("==================================================");
        $display("Final LED Status: %b", led);
        $display("==================================================");

        #(CLK_PERIOD * 100);
        $finish;
    end

    //--------------------------------------------------------------------------
    // Timeout Watchdog
    //--------------------------------------------------------------------------
    initial begin
        #(CLK_PERIOD * 1000000);
        $display("ERROR: Testbench timeout!");
        $finish;
    end

    //--------------------------------------------------------------------------
    // UART Monitor
    //--------------------------------------------------------------------------
    reg [7:0] uart_rx_byte;
    reg uart_byte_valid;

    initial begin
        uart_byte_valid = 0;
    end

    // Simple UART RX monitor (115200 baud)
    always @(negedge uart_tx) begin
        if (rst_n) begin
            // Wait for middle of start bit
            #(CLK_PERIOD * 434);

            // Sample 8 data bits
            repeat(8) begin
                #(CLK_PERIOD * 868);
                uart_rx_byte = {uart_tx, uart_rx_byte[7:1]};
            end

            // Wait for stop bit
            #(CLK_PERIOD * 868);

            uart_byte_valid = 1;
            $display("UART TX: 0x%02X (%d)", uart_rx_byte, uart_rx_byte);
            #10;
            uart_byte_valid = 0;
        end
    end

    //--------------------------------------------------------------------------
    // State Monitor
    //--------------------------------------------------------------------------
    reg [3:0] prev_state;

    always @(posedge clk) begin
        if (led[15:12] != prev_state) begin
            case (led[15:12])
                4'd0:  $display("  State: IDLE");
                4'd1:  $display("  State: TRAIN_START");
                4'd2:  $display("  State: TRAIN_D_REAL");
                4'd3:  $display("  State: TRAIN_G_FWD");
                4'd4:  $display("  State: TRAIN_D_FAKE");
                4'd5:  $display("  State: BACKPROP_D");
                4'd6:  $display("  State: BACKPROP_G");
                4'd7:  $display("  State: UPDATE_WEIGHTS");
                4'd8:  $display("  State: GENERATE_IMG");
                4'd9:  $display("  State: SEND_UART");
                4'd10: $display("  State: DONE");
                default: $display("  State: UNKNOWN (%d)", led[15:12]);
            endcase
            prev_state <= led[15:12];
        end
    end

endmodule

//==============================================================================
// Standalone GAN Controller Testbench
//==============================================================================
module gan_controller_tb;

    parameter DATA_WIDTH = 16;
    parameter CLK_PERIOD = 10;

    reg clk, rst_n;
    reg start_train, start_generate;
    wire busy, done;

    reg signed [15:0] z0, z1;
    reg signed [15:0] x_real [0:8];

    wire signed [15:0] x_gen [0:8];
    wire signed [15:0] d_real, d_fake;
    wire [15:0] epoch_count, loss_d, loss_g;

    // Clock
    initial begin
        clk = 0;
        forever #(CLK_PERIOD/2) clk = ~clk;
    end

    // DUT
    gan_controller u_dut (
        .clk(clk),
        .rst_n(rst_n),
        .start_train(start_train),
        .start_generate(start_generate),
        .busy(busy),
        .done(done),
        .z0(z0), .z1(z1),
        .x_real_0(x_real[0]), .x_real_1(x_real[1]), .x_real_2(x_real[2]),
        .x_real_3(x_real[3]), .x_real_4(x_real[4]), .x_real_5(x_real[5]),
        .x_real_6(x_real[6]), .x_real_7(x_real[7]), .x_real_8(x_real[8]),
        .x_gen_0(x_gen[0]), .x_gen_1(x_gen[1]), .x_gen_2(x_gen[2]),
        .x_gen_3(x_gen[3]), .x_gen_4(x_gen[4]), .x_gen_5(x_gen[5]),
        .x_gen_6(x_gen[6]), .x_gen_7(x_gen[7]), .x_gen_8(x_gen[8]),
        .d_real(d_real),
        .d_fake(d_fake),
        .epoch_count(epoch_count),
        .loss_d(loss_d),
        .loss_g(loss_g)
    );

    integer i;

    initial begin
        rst_n = 0;
        start_train = 0;
        start_generate = 0;
        z0 = 16'sd512;  // 0.5 in Q6.10
        z1 = 16'sd512;

        // Cross pattern
        x_real[0] = 16'sd0;
        x_real[1] = 16'sd1024;
        x_real[2] = 16'sd0;
        x_real[3] = 16'sd1024;
        x_real[4] = 16'sd1024;
        x_real[5] = 16'sd1024;
        x_real[6] = 16'sd0;
        x_real[7] = 16'sd1024;
        x_real[8] = 16'sd0;

        #(CLK_PERIOD * 5);
        rst_n = 1;
        #(CLK_PERIOD * 10);

        $display("=== GAN Controller Test ===");

        // Test generation
        $display("Testing image generation...");
        @(posedge clk);
        start_generate = 1;
        @(posedge clk);
        start_generate = 0;

        wait(done);
        #(CLK_PERIOD);

        $display("Generated image (Q6.10):");
        for (i = 0; i < 9; i = i + 1) begin
            $display("  x[%d] = %d (%f)", i, x_gen[i], $itor(x_gen[i]) / 1024.0);
        end

        #(CLK_PERIOD * 100);
        $finish;
    end

    initial begin
        #(CLK_PERIOD * 100000);
        $display("Timeout!");
        $finish;
    end

endmodule
