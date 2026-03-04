//==============================================================================
// GAN Top Module - Basys 3 Demo
// Wraps the generator for switch-input / LED-output demo
// Target: Basys 3 (Artix-7 XC7A35T-1CPG236C)
// 29th LSI Design Contest
//
// I/O:
//   SW[1:0]   -> selects latent vector (4 combinations)
//   Center btn -> reset
//   LED[8:0]  -> 3x3 generated image (thresholded at 0.5)
//==============================================================================

module gan_top (
    input  wire       clk,        // 100 MHz system clock (W5)
    input  wire       rst,        // Active-high reset, center button (U18)
    input  wire [1:0] z_in,       // Latent vector select (SW0, SW1)
    output reg  [8:0] pixels      // Generated 3x3 image on LEDs
);

    //--------------------------------------------------------------------------
    // Reset inversion (generator uses active-low rst_n)
    //--------------------------------------------------------------------------
    wire rst_n = ~rst;

    //--------------------------------------------------------------------------
    // Map switches to Q8.8 latent values
    // SW=0 -> -0.5 (Q8.8: -128),  SW=1 -> +0.5 (Q8.8: +128)
    // Gives 4 distinct input combinations
    //--------------------------------------------------------------------------
    wire signed [15:0] z0 = z_in[0] ? 16'sd128 : -16'sd128;
    wire signed [15:0] z1 = z_in[1] ? 16'sd128 : -16'sd128;

    //--------------------------------------------------------------------------
    // Generator outputs (Q8.8 signed, 9 pixels)
    //--------------------------------------------------------------------------
    wire signed [15:0] x0, x1, x2, x3, x4, x5, x6, x7, x8;
    wire gen_done;

    //--------------------------------------------------------------------------
    // Start control: auto-start after reset, re-trigger on switch change
    //--------------------------------------------------------------------------
    reg [1:0] z_in_prev;
    reg       start_gen;
    reg       init_done;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            z_in_prev <= 2'b00;
            start_gen <= 1'b0;
            init_done <= 1'b0;
        end else begin
            z_in_prev <= z_in;

            if (!init_done) begin
                // Auto-start on first cycle after reset
                start_gen <= 1'b1;
                init_done <= 1'b1;
            end else if (z_in != z_in_prev) begin
                // Re-trigger when switches change
                start_gen <= 1'b1;
            end else begin
                start_gen <= 1'b0;
            end
        end
    end

    //--------------------------------------------------------------------------
    // Generator Instance
    //--------------------------------------------------------------------------
    generator u_gen (
        .clk    (clk),
        .rst_n  (rst_n),
        .start  (start_gen),
        .z0     (z0),
        .z1     (z1),
        .x0     (x0),
        .x1     (x1),
        .x2     (x2),
        .x3     (x3),
        .x4     (x4),
        .x5     (x5),
        .x6     (x6),
        .x7     (x7),
        .x8     (x8),
        .done   (gen_done),
        // Backprop debug outputs - unused in demo mode
        .hz2_0  (),
        .hz2_1  (),
        .hz2_2  (),
        .ha2_0  (),
        .ha2_1  (),
        .ha2_2  (),
        .oz3_0  (),
        .oz3_1  (),
        .oz3_2  (),
        .oz3_3  (),
        .oz3_4  (),
        .oz3_5  (),
        .oz3_6  (),
        .oz3_7  (),
        .oz3_8  ()
    );

    //--------------------------------------------------------------------------
    // LED output: latch on generator done, threshold at 0.5
    // In Q8.8 format, 0.5 = 128 (16'sh0080)
    //--------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pixels <= 9'b0;
        end else if (gen_done) begin
            pixels[0] <= (x0 > 16'sh0080);
            pixels[1] <= (x1 > 16'sh0080);
            pixels[2] <= (x2 > 16'sh0080);
            pixels[3] <= (x3 > 16'sh0080);
            pixels[4] <= (x4 > 16'sh0080);
            pixels[5] <= (x5 > 16'sh0080);
            pixels[6] <= (x6 > 16'sh0080);
            pixels[7] <= (x7 > 16'sh0080);
            pixels[8] <= (x8 > 16'sh0080);
        end
    end

endmodule
