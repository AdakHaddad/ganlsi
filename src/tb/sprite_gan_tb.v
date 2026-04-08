//==============================================================================
// Sprite GAN Testbench (Multi-Sprite)
// Tests the sprite_generator module with weight bank selection
// Target: 29th LSI Design Contest
//==============================================================================

`timescale 1ns / 1ps

module sprite_gan_tb;

    // Parameters
    parameter DATA_WIDTH = 16;
    parameter FRAC_BITS  = 8;
    parameter G_INPUT    = 4;
    parameter G_HIDDEN   = 16;
    parameter IMG_PIXELS = 64;
    parameter IMG_SIZE   = 8;
    parameter N_SPRITES  = 8;

    parameter CLK_PERIOD = 10;  // 100 MHz

    // Signals
    reg                          clk;
    reg                          rst_n;
    reg                          gen_start;
    reg  [2:0]                   sprite_sel;
    reg  signed [DATA_WIDTH-1:0] z_in [0:G_INPUT-1];
    wire signed [DATA_WIDTH-1:0] gen_pixels [0:IMG_PIXELS-1];
    wire                         gen_done;

    // Sprite names for display
    reg [8*10-1:0] sprite_names [0:7];
    initial begin
        sprite_names[0] = "smiley";
        sprite_names[1] = "heart";
        sprite_names[2] = "arrow";
        sprite_names[3] = "diamond";
        sprite_names[4] = "star";
        sprite_names[5] = "cross";
        sprite_names[6] = "invader";
        sprite_names[7] = "skull";
    end

    // Generator instance
    sprite_generator #(
        .DATA_WIDTH  (DATA_WIDTH),
        .FRAC_BITS   (FRAC_BITS),
        .G_INPUT     (G_INPUT),
        .G_HIDDEN    (G_HIDDEN),
        .IMG_PIXELS  (IMG_PIXELS),
        .N_SPRITES   (N_SPRITES),
        .MEM_FILE_W2 ("../weights/sprite_w_g2.mem"),
        .MEM_FILE_B2 ("../weights/sprite_b_g2.mem"),
        .MEM_FILE_W3 ("../weights/sprite_w_g3.mem"),
        .MEM_FILE_B3 ("../weights/sprite_b_g3.mem")
    ) u_gen (
        .clk        (clk),
        .rst_n      (rst_n),
        .start      (gen_start),
        .sprite_sel (sprite_sel),
        .z_in       (z_in),
        .pixels     (gen_pixels),
        .done       (gen_done)
    );

    // Clock generation
    initial clk = 0;
    always #(CLK_PERIOD/2) clk = ~clk;

    // Test procedure
    integer i, j, row, col;
    integer pass_count, fail_count;
    integer cycle_count;

    initial begin
        $display("==============================================================");
        $display("SPRITE GAN TESTBENCH - 8x8 Multi-Sprite Generator");
        $display("Architecture: G(%0d -> %0d -> %0d) x %0d sprites",
                 G_INPUT, G_HIDDEN, IMG_PIXELS, N_SPRITES);
        $display("==============================================================");

        // Initialize
        rst_n      = 0;
        gen_start  = 0;
        sprite_sel = 3'd0;
        for (i = 0; i < G_INPUT; i = i + 1)
            z_in[i] = 16'sd0;

        pass_count = 0;
        fail_count = 0;

        // Reset
        repeat (10) @(posedge clk);
        rst_n = 1;
        repeat (5) @(posedge clk);

        //----------------------------------------------------------------------
        // TEST 1: Generate sprite 0 (smiley) with z = [+0.5, -0.3, +0.7, -0.1]
        //----------------------------------------------------------------------
        $display("\n--- TEST 1: Sprite 0 (smiley), z = [0.5, -0.3, 0.7, -0.1] ---");

        sprite_sel = 3'd0;
        z_in[0] = 16'sd128;   //  0.5 * 256
        z_in[1] = -16'sd77;   // -0.3 * 256
        z_in[2] = 16'sd179;   //  0.7 * 256
        z_in[3] = -16'sd26;   // -0.1 * 256

        @(posedge clk);
        gen_start = 1;
        @(posedge clk);
        gen_start = 0;

        // Count cycles until done
        cycle_count = 0;
        while (!gen_done && cycle_count < 100000) begin
            @(posedge clk);
            cycle_count = cycle_count + 1;
        end

        if (gen_done) begin
            $display("Generation completed in %0d clock cycles", cycle_count);
            $display("\nGenerated 8x8 sprite (Q8.8 values and thresholded):");

            // Print as 8x8 grid
            $display("+----------------+");
            for (row = 0; row < IMG_SIZE; row = row + 1) begin
                $write("|");
                for (col = 0; col < IMG_SIZE; col = col + 1) begin
                    i = row * IMG_SIZE + col;
                    if (gen_pixels[i] > 16'sh0080)
                        $write("##");
                    else
                        $write("..");
                end
                $display("|");
            end
            $display("+----------------+");

            // Print raw Q8.8 values
            $display("\nRaw Q8.8 pixel values:");
            for (row = 0; row < IMG_SIZE; row = row + 1) begin
                $write("  Row %0d: ", row);
                for (col = 0; col < IMG_SIZE; col = col + 1) begin
                    i = row * IMG_SIZE + col;
                    $write("%4d ", gen_pixels[i]);
                end
                $display("");
            end

            pass_count = pass_count + 1;
        end else begin
            $display("ERROR: Generation did not complete within timeout!");
            fail_count = fail_count + 1;
        end

        //----------------------------------------------------------------------
        // TEST 2: Generate sprite 1 (heart) with z = [+0.5, +0.5, +0.5, +0.5]
        //----------------------------------------------------------------------
        $display("\n--- TEST 2: Sprite 1 (heart), z = [+0.5 all] ---");

        sprite_sel = 3'd1;
        z_in[0] = 16'sd128;   // 0.5
        z_in[1] = 16'sd128;   // 0.5
        z_in[2] = 16'sd128;   // 0.5
        z_in[3] = 16'sd128;   // 0.5

        repeat (5) @(posedge clk);
        gen_start = 1;
        @(posedge clk);
        gen_start = 0;

        cycle_count = 0;
        while (!gen_done && cycle_count < 100000) begin
            @(posedge clk);
            cycle_count = cycle_count + 1;
        end

        if (gen_done) begin
            $display("Generation completed in %0d cycles", cycle_count);

            $display("+----------------+");
            for (row = 0; row < IMG_SIZE; row = row + 1) begin
                $write("|");
                for (col = 0; col < IMG_SIZE; col = col + 1) begin
                    i = row * IMG_SIZE + col;
                    if (gen_pixels[i] > 16'sh0080)
                        $write("##");
                    else
                        $write("..");
                end
                $display("|");
            end
            $display("+----------------+");

            pass_count = pass_count + 1;
        end else begin
            $display("ERROR: Timeout!");
            fail_count = fail_count + 1;
        end

        //----------------------------------------------------------------------
        // TEST 3: Generate sprite 6 (invader) with z = [-0.5 all]
        //----------------------------------------------------------------------
        $display("\n--- TEST 3: Sprite 6 (invader), z = [-0.5 all] ---");

        sprite_sel = 3'd6;
        z_in[0] = -16'sd128;
        z_in[1] = -16'sd128;
        z_in[2] = -16'sd128;
        z_in[3] = -16'sd128;

        repeat (5) @(posedge clk);
        gen_start = 1;
        @(posedge clk);
        gen_start = 0;

        cycle_count = 0;
        while (!gen_done && cycle_count < 100000) begin
            @(posedge clk);
            cycle_count = cycle_count + 1;
        end

        if (gen_done) begin
            $display("Generation completed in %0d cycles", cycle_count);

            $display("+----------------+");
            for (row = 0; row < IMG_SIZE; row = row + 1) begin
                $write("|");
                for (col = 0; col < IMG_SIZE; col = col + 1) begin
                    i = row * IMG_SIZE + col;
                    if (gen_pixels[i] > 16'sh0080)
                        $write("##");
                    else
                        $write("..");
                end
                $display("|");
            end
            $display("+----------------+");

            pass_count = pass_count + 1;
        end else begin
            $display("ERROR: Timeout!");
            fail_count = fail_count + 1;
        end

        //----------------------------------------------------------------------
        // TEST 4: Sweep all 8 sprites with z = [+0.5 all]
        //----------------------------------------------------------------------
        $display("\n--- TEST 4: All 8 Sprites Sweep ---");

        z_in[0] = 16'sd128;
        z_in[1] = 16'sd128;
        z_in[2] = 16'sd128;
        z_in[3] = 16'sd128;

        for (j = 0; j < N_SPRITES; j = j + 1) begin
            sprite_sel = j[2:0];

            repeat (5) @(posedge clk);
            gen_start = 1;
            @(posedge clk);
            gen_start = 0;

            cycle_count = 0;
            while (!gen_done && cycle_count < 100000) begin
                @(posedge clk);
                cycle_count = cycle_count + 1;
            end

            if (gen_done) begin
                // Count active pixels
                pass_count = pass_count + 1;
                begin : count_block
                    integer active_pixels;
                    active_pixels = 0;
                    for (i = 0; i < IMG_PIXELS; i = i + 1)
                        if (gen_pixels[i] > 16'sh0080)
                            active_pixels = active_pixels + 1;

                    $display("  Sprite %0d (%0s) -> %0d/64 pixels active (%0d cycles)",
                             j[2:0], sprite_names[j], active_pixels, cycle_count);

                    // Print ASCII sprite
                    $display("  +----------------+");
                    for (row = 0; row < IMG_SIZE; row = row + 1) begin
                        $write("  |");
                        for (col = 0; col < IMG_SIZE; col = col + 1) begin
                            i = row * IMG_SIZE + col;
                            if (gen_pixels[i] > 16'sh0080)
                                $write("##");
                            else
                                $write("..");
                        end
                        $display("|");
                    end
                    $display("  +----------------+");
                end
            end else begin
                $display("  Sprite %0d -> TIMEOUT!", j[2:0]);
                fail_count = fail_count + 1;
            end
        end

        //----------------------------------------------------------------------
        // Summary
        //----------------------------------------------------------------------
        $display("\n==============================================================");
        $display("TEST SUMMARY: %0d passed, %0d failed", pass_count, fail_count);
        $display("==============================================================");

        $finish;
    end

    // Watchdog timer
    initial begin
        #(CLK_PERIOD * 500000);
        $display("\nERROR: Global timeout reached!");
        $finish;
    end

endmodule
