//==============================================================================
// Discriminator Module - Verilog-2001
// Architecture: 9 inputs -> 3 hidden (ReLU) -> 1 output (Sigmoid)
// Target: Basys 3 (Artix-7) - 29th LSI Design Contest
//==============================================================================

module discriminator (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        start,

    // Input image (flattened 3x3 = 9 pixels, Q8.8 format)
    input  wire signed [15:0] x0, x1, x2, x3, x4, x5, x6, x7, x8,

    output reg  signed [15:0] y,             // Output probability
    output reg         done,

    // Expose intermediate values for backprop
    output reg  signed [15:0] z2_0, z2_1, z2_2,  // Pre-ReLU
    output reg  signed [15:0] a2_0, a2_1, a2_2,  // Post-ReLU
    output reg  signed [15:0] z3                  // Pre-Sigmoid
);

    // Parameters
    parameter DATA_WIDTH = 16;
    parameter FRAC_BITS = 8;
    parameter IMG_PIXELS = 9;
    parameter D_HIDDEN = 3;

    //--------------------------------------------------------------------------
    // Weight storage - Layer 2: W_d2 [3][9]
    //--------------------------------------------------------------------------
    // Row 0: [-0.0809, 0.0325, -0.1712, 0.0319, -0.003, 0.1093, 0.0077, -0.0007, 0.0371]
    wire signed [15:0] W_d2_0_0 = -16'sd21;
    wire signed [15:0] W_d2_0_1 =  16'sd8;
    wire signed [15:0] W_d2_0_2 = -16'sd44;
    wire signed [15:0] W_d2_0_3 =  16'sd8;
    wire signed [15:0] W_d2_0_4 = -16'sd1;
    wire signed [15:0] W_d2_0_5 =  16'sd28;
    wire signed [15:0] W_d2_0_6 =  16'sd2;
    wire signed [15:0] W_d2_0_7 =  16'sd0;
    wire signed [15:0] W_d2_0_8 =  16'sd10;

    // Row 1: [-0.2944, -0.0755, -0.0102, 0.0313, -0.0165, 0.1109, -0.1214, 0.1533, -0.0226]
    wire signed [15:0] W_d2_1_0 = -16'sd75;
    wire signed [15:0] W_d2_1_1 = -16'sd19;
    wire signed [15:0] W_d2_1_2 = -16'sd3;
    wire signed [15:0] W_d2_1_3 =  16'sd8;
    wire signed [15:0] W_d2_1_4 = -16'sd4;
    wire signed [15:0] W_d2_1_5 =  16'sd28;
    wire signed [15:0] W_d2_1_6 = -16'sd31;
    wire signed [15:0] W_d2_1_7 =  16'sd39;
    wire signed [15:0] W_d2_1_8 = -16'sd6;

    // Row 2: [0.1438, 0.137, -0.0241, -0.0865, 0.0628, -0.0864, -0.1114, -0.077, 0.1117]
    wire signed [15:0] W_d2_2_0 =  16'sd37;
    wire signed [15:0] W_d2_2_1 =  16'sd35;
    wire signed [15:0] W_d2_2_2 = -16'sd6;
    wire signed [15:0] W_d2_2_3 = -16'sd22;
    wire signed [15:0] W_d2_2_4 =  16'sd16;
    wire signed [15:0] W_d2_2_5 = -16'sd22;
    wire signed [15:0] W_d2_2_6 = -16'sd29;
    wire signed [15:0] W_d2_2_7 = -16'sd20;
    wire signed [15:0] W_d2_2_8 =  16'sd29;

    //--------------------------------------------------------------------------
    // Weight storage - Layer 3: W_d3 [1][3]
    //--------------------------------------------------------------------------
    // [-0.1088, 0.0033, 0.0553]
    wire signed [15:0] W_d3_0 = -16'sd28;
    wire signed [15:0] W_d3_1 =  16'sd1;
    wire signed [15:0] W_d3_2 =  16'sd14;

    //--------------------------------------------------------------------------
    // Biases (all zero per spec)
    //--------------------------------------------------------------------------
    wire signed [15:0] b_d2_0 = 16'sd0;
    wire signed [15:0] b_d2_1 = 16'sd0;
    wire signed [15:0] b_d2_2 = 16'sd0;
    wire signed [15:0] b_d3   = 16'sd0;

    //--------------------------------------------------------------------------
    // State Machine
    //--------------------------------------------------------------------------
    parameter [2:0] IDLE           = 3'd0;
    parameter [2:0] LAYER2_COMPUTE = 3'd1;
    parameter [2:0] LAYER2_ACTIVATE= 3'd2;
    parameter [2:0] LAYER3_COMPUTE = 3'd3;
    parameter [2:0] LAYER3_ACTIVATE= 3'd4;
    parameter [2:0] OUTPUT_DONE    = 3'd5;

    reg [2:0] state;
    reg [3:0] compute_idx;

    // Accumulators (32-bit for intermediate precision)
    reg signed [31:0] acc0, acc1, acc2;
    reg signed [31:0] acc3;

    // Sigmoid LUT
    reg  signed [15:0] sigmoid_in;
    wire signed [15:0] sigmoid_out;

    sigmoid_lut u_sigmoid (
        .x(sigmoid_in),
        .y(sigmoid_out)
    );

    //--------------------------------------------------------------------------
    // Main Logic
    //--------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
            done <= 1'b0;
            compute_idx <= 4'd0;
            y <= 16'd0;
            z3 <= 16'd0;
            z2_0 <= 16'd0; z2_1 <= 16'd0; z2_2 <= 16'd0;
            a2_0 <= 16'd0; a2_1 <= 16'd0; a2_2 <= 16'd0;
            acc0 <= 32'd0; acc1 <= 32'd0; acc2 <= 32'd0;
            acc3 <= 32'd0;
            sigmoid_in <= 16'd0;
        end else begin
            case (state)
                IDLE: begin
                    done <= 1'b0;
                    if (start) begin
                        state <= LAYER2_COMPUTE;
                        compute_idx <= 4'd0;
                        // Initialize with bias (shifted for accumulator precision)
                        acc0 <= {{16{b_d2_0[15]}}, b_d2_0} << FRAC_BITS;
                        acc1 <= {{16{b_d2_1[15]}}, b_d2_1} << FRAC_BITS;
                        acc2 <= {{16{b_d2_2[15]}}, b_d2_2} << FRAC_BITS;
                    end
                end

                LAYER2_COMPUTE: begin
                    // Parallel MAC for all 3 hidden units
                    case (compute_idx)
                        4'd0: begin
                            acc0 <= acc0 + W_d2_0_0 * x0;
                            acc1 <= acc1 + W_d2_1_0 * x0;
                            acc2 <= acc2 + W_d2_2_0 * x0;
                        end
                        4'd1: begin
                            acc0 <= acc0 + W_d2_0_1 * x1;
                            acc1 <= acc1 + W_d2_1_1 * x1;
                            acc2 <= acc2 + W_d2_2_1 * x1;
                        end
                        4'd2: begin
                            acc0 <= acc0 + W_d2_0_2 * x2;
                            acc1 <= acc1 + W_d2_1_2 * x2;
                            acc2 <= acc2 + W_d2_2_2 * x2;
                        end
                        4'd3: begin
                            acc0 <= acc0 + W_d2_0_3 * x3;
                            acc1 <= acc1 + W_d2_1_3 * x3;
                            acc2 <= acc2 + W_d2_2_3 * x3;
                        end
                        4'd4: begin
                            acc0 <= acc0 + W_d2_0_4 * x4;
                            acc1 <= acc1 + W_d2_1_4 * x4;
                            acc2 <= acc2 + W_d2_2_4 * x4;
                        end
                        4'd5: begin
                            acc0 <= acc0 + W_d2_0_5 * x5;
                            acc1 <= acc1 + W_d2_1_5 * x5;
                            acc2 <= acc2 + W_d2_2_5 * x5;
                        end
                        4'd6: begin
                            acc0 <= acc0 + W_d2_0_6 * x6;
                            acc1 <= acc1 + W_d2_1_6 * x6;
                            acc2 <= acc2 + W_d2_2_6 * x6;
                        end
                        4'd7: begin
                            acc0 <= acc0 + W_d2_0_7 * x7;
                            acc1 <= acc1 + W_d2_1_7 * x7;
                            acc2 <= acc2 + W_d2_2_7 * x7;
                        end
                        4'd8: begin
                            acc0 <= acc0 + W_d2_0_8 * x8;
                            acc1 <= acc1 + W_d2_1_8 * x8;
                            acc2 <= acc2 + W_d2_2_8 * x8;
                        end
                    endcase

                    if (compute_idx == 4'd8) begin
                        state <= LAYER2_ACTIVATE;
                        compute_idx <= 4'd0;
                    end else begin
                        compute_idx <= compute_idx + 4'd1;
                    end
                end

                LAYER2_ACTIVATE: begin
                    // Extract z2 (truncate accumulator)
                    z2_0 <= acc0[FRAC_BITS +: 16];
                    z2_1 <= acc1[FRAC_BITS +: 16];
                    z2_2 <= acc2[FRAC_BITS +: 16];

                    // Apply ReLU
                    a2_0 <= (acc0[31] == 1'b0) ? acc0[FRAC_BITS +: 16] : 16'd0;
                    a2_1 <= (acc1[31] == 1'b0) ? acc1[FRAC_BITS +: 16] : 16'd0;
                    a2_2 <= (acc2[31] == 1'b0) ? acc2[FRAC_BITS +: 16] : 16'd0;

                    // Initialize layer 3 accumulator
                    acc3 <= {{16{b_d3[15]}}, b_d3} << FRAC_BITS;
                    state <= LAYER3_COMPUTE;
                end

                LAYER3_COMPUTE: begin
                    case (compute_idx)
                        4'd0: acc3 <= acc3 + W_d3_0 * a2_0;
                        4'd1: acc3 <= acc3 + W_d3_1 * a2_1;
                        4'd2: acc3 <= acc3 + W_d3_2 * a2_2;
                    endcase

                    if (compute_idx == 4'd2) begin
                        state <= LAYER3_ACTIVATE;
                    end else begin
                        compute_idx <= compute_idx + 4'd1;
                    end
                end

                LAYER3_ACTIVATE: begin
                    z3 <= acc3[FRAC_BITS +: 16];
                    sigmoid_in <= acc3[FRAC_BITS +: 16];
                    state <= OUTPUT_DONE;
                end

                OUTPUT_DONE: begin
                    y <= sigmoid_out;
                    done <= 1'b1;
                    state <= IDLE;
                end

                default: state <= IDLE;
            endcase
        end
    end

endmodule
