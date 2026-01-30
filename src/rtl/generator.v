//==============================================================================
// Generator Module - Verilog-2001
// Architecture: 2 inputs -> 3 hidden (ReLU) -> 9 outputs (Sigmoid)
// Target: Basys 3 (Artix-7) - 29th LSI Design Contest
//==============================================================================

module generator (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        start,

    // Latent input (2 values, Q8.8 format)
    input  wire signed [15:0] z0, z1,

    // Generated image output (9 pixels, Q8.8 format)
    output reg  signed [15:0] x0, x1, x2, x3, x4, x5, x6, x7, x8,
    output reg         done,

    // Expose intermediate values for backprop
    output reg  signed [15:0] hz2_0, hz2_1, hz2_2,  // Pre-ReLU (hidden z2)
    output reg  signed [15:0] ha2_0, ha2_1, ha2_2,  // Post-ReLU (hidden a2)
    output reg  signed [15:0] oz3_0, oz3_1, oz3_2, oz3_3, oz3_4,  // Pre-Sigmoid
    output reg  signed [15:0] oz3_5, oz3_6, oz3_7, oz3_8
);

    // Parameters
    parameter DATA_WIDTH = 16;
    parameter FRAC_BITS = 8;

    //--------------------------------------------------------------------------
    // Weight storage - Layer 2: W_g2 [3][2]
    // [[0.0538, 0.0862], [0.1834, 0.0319], [-0.2259, -0.1308]]
    //--------------------------------------------------------------------------
    wire signed [15:0] W_g2_0_0 =  16'sd14;   // 0.0538 * 256
    wire signed [15:0] W_g2_0_1 =  16'sd22;   // 0.0862 * 256
    wire signed [15:0] W_g2_1_0 =  16'sd47;   // 0.1834 * 256
    wire signed [15:0] W_g2_1_1 =  16'sd8;    // 0.0319 * 256
    wire signed [15:0] W_g2_2_0 = -16'sd58;   // -0.2259 * 256
    wire signed [15:0] W_g2_2_1 = -16'sd33;   // -0.1308 * 256

    //--------------------------------------------------------------------------
    // Weight storage - Layer 3: W_g3 [9][3]
    //--------------------------------------------------------------------------
    // Row 0: [-0.0434, -0.0205, 0.0489]
    wire signed [15:0] W_g3_0_0 = -16'sd11;
    wire signed [15:0] W_g3_0_1 = -16'sd5;
    wire signed [15:0] W_g3_0_2 =  16'sd13;

    // Row 1: [0.0343, -0.0124, 0.1035]
    wire signed [15:0] W_g3_1_0 =  16'sd9;
    wire signed [15:0] W_g3_1_1 = -16'sd3;
    wire signed [15:0] W_g3_1_2 =  16'sd26;

    // Row 2: [0.3578, 0.149, 0.0727]
    wire signed [15:0] W_g3_2_0 =  16'sd92;
    wire signed [15:0] W_g3_2_1 =  16'sd38;
    wire signed [15:0] W_g3_2_2 =  16'sd19;

    // Row 3: [0.2769, 0.1409, -0.0303]
    wire signed [15:0] W_g3_3_0 =  16'sd71;
    wire signed [15:0] W_g3_3_1 =  16'sd36;
    wire signed [15:0] W_g3_3_2 = -16'sd8;

    // Row 4: [-0.135, 0.1417, 0.0294]
    wire signed [15:0] W_g3_4_0 = -16'sd35;
    wire signed [15:0] W_g3_4_1 =  16'sd36;
    wire signed [15:0] W_g3_4_2 =  16'sd8;

    // Row 5: [0.3035, 0.0671, -0.0787]
    wire signed [15:0] W_g3_5_0 =  16'sd78;
    wire signed [15:0] W_g3_5_1 =  16'sd17;
    wire signed [15:0] W_g3_5_2 = -16'sd20;

    // Row 6: [0.0725, -0.1207, 0.0888]
    wire signed [15:0] W_g3_6_0 =  16'sd19;
    wire signed [15:0] W_g3_6_1 = -16'sd31;
    wire signed [15:0] W_g3_6_2 =  16'sd23;

    // Row 7: [-0.0063, 0.0717, -0.1147]
    wire signed [15:0] W_g3_7_0 = -16'sd2;
    wire signed [15:0] W_g3_7_1 =  16'sd18;
    wire signed [15:0] W_g3_7_2 = -16'sd29;

    // Row 8: [0.0715, 0.163, -0.1069]
    wire signed [15:0] W_g3_8_0 =  16'sd18;
    wire signed [15:0] W_g3_8_1 =  16'sd42;
    wire signed [15:0] W_g3_8_2 = -16'sd27;

    //--------------------------------------------------------------------------
    // Biases (all zero)
    //--------------------------------------------------------------------------
    wire signed [15:0] b_g2_0 = 16'sd0;
    wire signed [15:0] b_g2_1 = 16'sd0;
    wire signed [15:0] b_g2_2 = 16'sd0;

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
    reg [3:0] output_idx;

    // Accumulators
    reg signed [31:0] acc_h0, acc_h1, acc_h2;  // Hidden layer
    reg signed [31:0] acc_o0, acc_o1, acc_o2, acc_o3, acc_o4;
    reg signed [31:0] acc_o5, acc_o6, acc_o7, acc_o8;

    // Sigmoid for output (time-multiplexed)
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
            output_idx <= 4'd0;

            hz2_0 <= 16'd0; hz2_1 <= 16'd0; hz2_2 <= 16'd0;
            ha2_0 <= 16'd0; ha2_1 <= 16'd0; ha2_2 <= 16'd0;
            oz3_0 <= 16'd0; oz3_1 <= 16'd0; oz3_2 <= 16'd0;
            oz3_3 <= 16'd0; oz3_4 <= 16'd0; oz3_5 <= 16'd0;
            oz3_6 <= 16'd0; oz3_7 <= 16'd0; oz3_8 <= 16'd0;

            x0 <= 16'd0; x1 <= 16'd0; x2 <= 16'd0;
            x3 <= 16'd0; x4 <= 16'd0; x5 <= 16'd0;
            x6 <= 16'd0; x7 <= 16'd0; x8 <= 16'd0;

            acc_h0 <= 32'd0; acc_h1 <= 32'd0; acc_h2 <= 32'd0;
            acc_o0 <= 32'd0; acc_o1 <= 32'd0; acc_o2 <= 32'd0;
            acc_o3 <= 32'd0; acc_o4 <= 32'd0; acc_o5 <= 32'd0;
            acc_o6 <= 32'd0; acc_o7 <= 32'd0; acc_o8 <= 32'd0;

            sigmoid_in <= 16'd0;
        end else begin
            case (state)
                IDLE: begin
                    done <= 1'b0;
                    if (start) begin
                        state <= LAYER2_COMPUTE;
                        compute_idx <= 4'd0;
                        // Initialize with bias
                        acc_h0 <= {{16{b_g2_0[15]}}, b_g2_0} << FRAC_BITS;
                        acc_h1 <= {{16{b_g2_1[15]}}, b_g2_1} << FRAC_BITS;
                        acc_h2 <= {{16{b_g2_2[15]}}, b_g2_2} << FRAC_BITS;
                    end
                end

                LAYER2_COMPUTE: begin
                    case (compute_idx)
                        4'd0: begin
                            acc_h0 <= acc_h0 + W_g2_0_0 * z0;
                            acc_h1 <= acc_h1 + W_g2_1_0 * z0;
                            acc_h2 <= acc_h2 + W_g2_2_0 * z0;
                        end
                        4'd1: begin
                            acc_h0 <= acc_h0 + W_g2_0_1 * z1;
                            acc_h1 <= acc_h1 + W_g2_1_1 * z1;
                            acc_h2 <= acc_h2 + W_g2_2_1 * z1;
                        end
                    endcase

                    if (compute_idx == 4'd1) begin
                        state <= LAYER2_ACTIVATE;
                        compute_idx <= 4'd0;
                    end else begin
                        compute_idx <= compute_idx + 4'd1;
                    end
                end

                LAYER2_ACTIVATE: begin
                    // Extract z2 and apply ReLU
                    hz2_0 <= acc_h0[FRAC_BITS +: 16];
                    hz2_1 <= acc_h1[FRAC_BITS +: 16];
                    hz2_2 <= acc_h2[FRAC_BITS +: 16];

                    ha2_0 <= (acc_h0[31] == 1'b0) ? acc_h0[FRAC_BITS +: 16] : 16'd0;
                    ha2_1 <= (acc_h1[31] == 1'b0) ? acc_h1[FRAC_BITS +: 16] : 16'd0;
                    ha2_2 <= (acc_h2[31] == 1'b0) ? acc_h2[FRAC_BITS +: 16] : 16'd0;

                    // Initialize output accumulators (bias = 0)
                    acc_o0 <= 32'd0; acc_o1 <= 32'd0; acc_o2 <= 32'd0;
                    acc_o3 <= 32'd0; acc_o4 <= 32'd0; acc_o5 <= 32'd0;
                    acc_o6 <= 32'd0; acc_o7 <= 32'd0; acc_o8 <= 32'd0;

                    state <= LAYER3_COMPUTE;
                end

                LAYER3_COMPUTE: begin
                    // MAC for all 9 outputs
                    case (compute_idx)
                        4'd0: begin
                            acc_o0 <= acc_o0 + W_g3_0_0 * ha2_0;
                            acc_o1 <= acc_o1 + W_g3_1_0 * ha2_0;
                            acc_o2 <= acc_o2 + W_g3_2_0 * ha2_0;
                            acc_o3 <= acc_o3 + W_g3_3_0 * ha2_0;
                            acc_o4 <= acc_o4 + W_g3_4_0 * ha2_0;
                            acc_o5 <= acc_o5 + W_g3_5_0 * ha2_0;
                            acc_o6 <= acc_o6 + W_g3_6_0 * ha2_0;
                            acc_o7 <= acc_o7 + W_g3_7_0 * ha2_0;
                            acc_o8 <= acc_o8 + W_g3_8_0 * ha2_0;
                        end
                        4'd1: begin
                            acc_o0 <= acc_o0 + W_g3_0_1 * ha2_1;
                            acc_o1 <= acc_o1 + W_g3_1_1 * ha2_1;
                            acc_o2 <= acc_o2 + W_g3_2_1 * ha2_1;
                            acc_o3 <= acc_o3 + W_g3_3_1 * ha2_1;
                            acc_o4 <= acc_o4 + W_g3_4_1 * ha2_1;
                            acc_o5 <= acc_o5 + W_g3_5_1 * ha2_1;
                            acc_o6 <= acc_o6 + W_g3_6_1 * ha2_1;
                            acc_o7 <= acc_o7 + W_g3_7_1 * ha2_1;
                            acc_o8 <= acc_o8 + W_g3_8_1 * ha2_1;
                        end
                        4'd2: begin
                            acc_o0 <= acc_o0 + W_g3_0_2 * ha2_2;
                            acc_o1 <= acc_o1 + W_g3_1_2 * ha2_2;
                            acc_o2 <= acc_o2 + W_g3_2_2 * ha2_2;
                            acc_o3 <= acc_o3 + W_g3_3_2 * ha2_2;
                            acc_o4 <= acc_o4 + W_g3_4_2 * ha2_2;
                            acc_o5 <= acc_o5 + W_g3_5_2 * ha2_2;
                            acc_o6 <= acc_o6 + W_g3_6_2 * ha2_2;
                            acc_o7 <= acc_o7 + W_g3_7_2 * ha2_2;
                            acc_o8 <= acc_o8 + W_g3_8_2 * ha2_2;
                        end
                    endcase

                    if (compute_idx == 4'd2) begin
                        state <= LAYER3_ACTIVATE;
                        output_idx <= 4'd0;
                    end else begin
                        compute_idx <= compute_idx + 4'd1;
                    end
                end

                LAYER3_ACTIVATE: begin
                    // Apply sigmoid to each output (time-multiplexed)
                    case (output_idx)
                        4'd0: begin
                            oz3_0 <= acc_o0[FRAC_BITS +: 16];
                            sigmoid_in <= acc_o0[FRAC_BITS +: 16];
                        end
                        4'd1: begin
                            x0 <= sigmoid_out;
                            oz3_1 <= acc_o1[FRAC_BITS +: 16];
                            sigmoid_in <= acc_o1[FRAC_BITS +: 16];
                        end
                        4'd2: begin
                            x1 <= sigmoid_out;
                            oz3_2 <= acc_o2[FRAC_BITS +: 16];
                            sigmoid_in <= acc_o2[FRAC_BITS +: 16];
                        end
                        4'd3: begin
                            x2 <= sigmoid_out;
                            oz3_3 <= acc_o3[FRAC_BITS +: 16];
                            sigmoid_in <= acc_o3[FRAC_BITS +: 16];
                        end
                        4'd4: begin
                            x3 <= sigmoid_out;
                            oz3_4 <= acc_o4[FRAC_BITS +: 16];
                            sigmoid_in <= acc_o4[FRAC_BITS +: 16];
                        end
                        4'd5: begin
                            x4 <= sigmoid_out;
                            oz3_5 <= acc_o5[FRAC_BITS +: 16];
                            sigmoid_in <= acc_o5[FRAC_BITS +: 16];
                        end
                        4'd6: begin
                            x5 <= sigmoid_out;
                            oz3_6 <= acc_o6[FRAC_BITS +: 16];
                            sigmoid_in <= acc_o6[FRAC_BITS +: 16];
                        end
                        4'd7: begin
                            x6 <= sigmoid_out;
                            oz3_7 <= acc_o7[FRAC_BITS +: 16];
                            sigmoid_in <= acc_o7[FRAC_BITS +: 16];
                        end
                        4'd8: begin
                            x7 <= sigmoid_out;
                            oz3_8 <= acc_o8[FRAC_BITS +: 16];
                            sigmoid_in <= acc_o8[FRAC_BITS +: 16];
                        end
                        4'd9: begin
                            x8 <= sigmoid_out;
                        end
                    endcase

                    if (output_idx == 4'd9) begin
                        state <= OUTPUT_DONE;
                    end else begin
                        output_idx <= output_idx + 4'd1;
                    end
                end

                OUTPUT_DONE: begin
                    done <= 1'b1;
                    state <= IDLE;
                end

                default: state <= IDLE;
            endcase
        end
    end

endmodule
