//==============================================================================
// GAN Backpropagation Module - Verilog-2001
// On-chip gradient computation and weight update
// 29th LSI Design Contest - Level 4
//
// Implements simplified backpropagation for:
// - Discriminator: BCE loss gradients
// - Generator: Adversarial loss gradients
//==============================================================================

module gan_backprop #(
    parameter DATA_WIDTH = 16,
    parameter FRAC_BITS = 10    // Q6.10 format
)(
    input  wire        clk,
    input  wire        rst_n,

    // Control
    input  wire        start_d_update,   // Start discriminator weight update
    input  wire        start_g_update,   // Start generator weight update
    output reg         busy,
    output reg         done,

    // Discriminator outputs (from forward pass)
    input  wire signed [DATA_WIDTH-1:0] d_real,     // D(x_real)
    input  wire signed [DATA_WIDTH-1:0] d_fake,     // D(G(z))

    // Generator hidden layer (for backprop through G)
    input  wire signed [DATA_WIDTH-1:0] g_h0, g_h1, g_h2,

    // Discriminator hidden layer
    input  wire signed [DATA_WIDTH-1:0] d_h0, d_h1, d_h2,

    // Learning rate (Q6.10 format)
    input  wire signed [DATA_WIDTH-1:0] lr,

    // Weight gradients output (for external weight update)
    // Discriminator L2 gradients (3 weights)
    output reg signed [DATA_WIDTH-1:0] dW_d2_0, dW_d2_1, dW_d2_2,

    // Discriminator L1 gradients (3x9 = 27 weights, simplified to 9)
    output reg signed [DATA_WIDTH-1:0] dW_d1_0, dW_d1_1, dW_d1_2,
    output reg signed [DATA_WIDTH-1:0] dW_d1_3, dW_d1_4, dW_d1_5,
    output reg signed [DATA_WIDTH-1:0] dW_d1_6, dW_d1_7, dW_d1_8,

    // Generator L2 gradients (9x3, simplified)
    output reg signed [DATA_WIDTH-1:0] dW_g2_0, dW_g2_1, dW_g2_2,

    // Generator L1 gradients (3x2)
    output reg signed [DATA_WIDTH-1:0] dW_g1_0, dW_g1_1,

    // Computed losses (for monitoring)
    output reg signed [DATA_WIDTH-1:0] loss_d,
    output reg signed [DATA_WIDTH-1:0] loss_g
);

    //--------------------------------------------------------------------------
    // Constants (Q6.10 format)
    //--------------------------------------------------------------------------
    localparam signed [DATA_WIDTH-1:0] ONE = 16'sd1024;     // 1.0 in Q6.10
    localparam signed [DATA_WIDTH-1:0] HALF = 16'sd512;     // 0.5 in Q6.10

    //--------------------------------------------------------------------------
    // State Machine
    //--------------------------------------------------------------------------
    localparam [2:0] IDLE          = 3'd0;
    localparam [2:0] COMPUTE_D_ERR = 3'd1;
    localparam [2:0] COMPUTE_D_GRAD = 3'd2;
    localparam [2:0] COMPUTE_G_ERR = 3'd3;
    localparam [2:0] COMPUTE_G_GRAD = 3'd4;
    localparam [2:0] DONE_STATE    = 3'd5;

    reg [2:0] state;
    reg [3:0] sub_state;
    reg update_d, update_g;

    //--------------------------------------------------------------------------
    // Intermediate Computation Registers
    //--------------------------------------------------------------------------
    reg signed [DATA_WIDTH-1:0] error_d_real;   // D(x_real) - 1
    reg signed [DATA_WIDTH-1:0] error_d_fake;   // D(G(z)) - 0 = D(G(z))
    reg signed [DATA_WIDTH-1:0] error_g;        // 1 - D(G(z)) for generator

    // Sigmoid derivative approximation: σ'(x) ≈ σ(x) * (1 - σ(x))
    reg signed [DATA_WIDTH-1:0] d_real_deriv;
    reg signed [DATA_WIDTH-1:0] d_fake_deriv;

    // Delta values for hidden layer
    reg signed [DATA_WIDTH-1:0] delta_d_h0, delta_d_h1, delta_d_h2;
    reg signed [DATA_WIDTH-1:0] delta_g_h0, delta_g_h1, delta_g_h2;

    // Temporary computation registers
    reg signed [31:0] temp_mult;
    reg signed [DATA_WIDTH-1:0] temp_result;

    //--------------------------------------------------------------------------
    // Sigmoid Derivative LUT Instance
    //--------------------------------------------------------------------------
    wire signed [DATA_WIDTH-1:0] sigmoid_deriv_in;
    wire signed [DATA_WIDTH-1:0] sigmoid_deriv_out;

    // Approximate sigmoid derivative: y * (1 - y) where y is sigmoid output
    assign sigmoid_deriv_in = d_real;  // Will be muxed based on state

    sigmoid_derivative u_sigmoid_deriv (
        .y(sigmoid_deriv_in),
        .dy(sigmoid_deriv_out)
    );

    //--------------------------------------------------------------------------
    // Main State Machine
    //--------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
            sub_state <= 4'd0;
            busy <= 1'b0;
            done <= 1'b0;
            update_d <= 1'b0;
            update_g <= 1'b0;

            error_d_real <= 16'd0;
            error_d_fake <= 16'd0;
            error_g <= 16'd0;

            dW_d2_0 <= 16'd0; dW_d2_1 <= 16'd0; dW_d2_2 <= 16'd0;
            dW_d1_0 <= 16'd0; dW_d1_1 <= 16'd0; dW_d1_2 <= 16'd0;
            dW_d1_3 <= 16'd0; dW_d1_4 <= 16'd0; dW_d1_5 <= 16'd0;
            dW_d1_6 <= 16'd0; dW_d1_7 <= 16'd0; dW_d1_8 <= 16'd0;
            dW_g2_0 <= 16'd0; dW_g2_1 <= 16'd0; dW_g2_2 <= 16'd0;
            dW_g1_0 <= 16'd0; dW_g1_1 <= 16'd0;

            loss_d <= 16'd0;
            loss_g <= 16'd0;
        end else begin
            done <= 1'b0;

            case (state)
                IDLE: begin
                    busy <= 1'b0;
                    if (start_d_update) begin
                        state <= COMPUTE_D_ERR;
                        update_d <= 1'b1;
                        update_g <= 1'b0;
                        busy <= 1'b1;
                        sub_state <= 4'd0;
                    end else if (start_g_update) begin
                        state <= COMPUTE_G_ERR;
                        update_d <= 1'b0;
                        update_g <= 1'b1;
                        busy <= 1'b1;
                        sub_state <= 4'd0;
                    end
                end

                //--------------------------------------------------------------
                // Discriminator Gradient Computation
                //--------------------------------------------------------------
                COMPUTE_D_ERR: begin
                    case (sub_state)
                        4'd0: begin
                            // Error for real sample: target = 1
                            // dL/dy = y - 1 (for MSE) or (y - 1)/(y*(1-y)) for BCE
                            // Simplified: error = d_real - ONE
                            error_d_real <= d_real - ONE;
                            sub_state <= 4'd1;
                        end
                        4'd1: begin
                            // Error for fake sample: target = 0
                            // error = d_fake - 0 = d_fake
                            error_d_fake <= d_fake;
                            sub_state <= 4'd2;
                        end
                        4'd2: begin
                            // Compute sigmoid derivative for d_real
                            // σ'(x) = σ(x) * (1 - σ(x))
                            temp_mult <= d_real * (ONE - d_real);
                            sub_state <= 4'd3;
                        end
                        4'd3: begin
                            d_real_deriv <= temp_mult[FRAC_BITS +: DATA_WIDTH];
                            // Compute sigmoid derivative for d_fake
                            temp_mult <= d_fake * (ONE - d_fake);
                            sub_state <= 4'd4;
                        end
                        4'd4: begin
                            d_fake_deriv <= temp_mult[FRAC_BITS +: DATA_WIDTH];
                            // Compute total loss (for monitoring)
                            // Loss_D ≈ (d_real - 1)^2 + d_fake^2
                            temp_mult <= error_d_real * error_d_real;
                            sub_state <= 4'd5;
                        end
                        4'd5: begin
                            loss_d <= temp_mult[FRAC_BITS +: DATA_WIDTH];
                            state <= COMPUTE_D_GRAD;
                            sub_state <= 4'd0;
                        end
                    endcase
                end

                COMPUTE_D_GRAD: begin
                    case (sub_state)
                        4'd0: begin
                            // dW_d2 = delta_out * hidden_activation
                            // delta_out = error * sigmoid_derivative
                            temp_mult <= error_d_real * d_real_deriv + error_d_fake * d_fake_deriv;
                            sub_state <= 4'd1;
                        end
                        4'd1: begin
                            temp_result <= temp_mult[FRAC_BITS +: DATA_WIDTH];
                            sub_state <= 4'd2;
                        end
                        4'd2: begin
                            // Gradient for W_d2[0] = delta * h0
                            temp_mult <= temp_result * d_h0;
                            sub_state <= 4'd3;
                        end
                        4'd3: begin
                            dW_d2_0 <= (temp_mult[FRAC_BITS +: DATA_WIDTH] * lr) >>> FRAC_BITS;
                            temp_mult <= temp_result * d_h1;
                            sub_state <= 4'd4;
                        end
                        4'd4: begin
                            dW_d2_1 <= (temp_mult[FRAC_BITS +: DATA_WIDTH] * lr) >>> FRAC_BITS;
                            temp_mult <= temp_result * d_h2;
                            sub_state <= 4'd5;
                        end
                        4'd5: begin
                            dW_d2_2 <= (temp_mult[FRAC_BITS +: DATA_WIDTH] * lr) >>> FRAC_BITS;
                            state <= DONE_STATE;
                            sub_state <= 4'd0;
                        end
                    endcase
                end

                //--------------------------------------------------------------
                // Generator Gradient Computation
                //--------------------------------------------------------------
                COMPUTE_G_ERR: begin
                    case (sub_state)
                        4'd0: begin
                            // Generator wants D(G(z)) to be high (close to 1)
                            // Loss_G = -log(D(G(z))) ≈ 1 - D(G(z)) for simplified gradient
                            error_g <= ONE - d_fake;
                            sub_state <= 4'd1;
                        end
                        4'd1: begin
                            // Compute loss for monitoring
                            temp_mult <= error_g * error_g;
                            sub_state <= 4'd2;
                        end
                        4'd2: begin
                            loss_g <= temp_mult[FRAC_BITS +: DATA_WIDTH];
                            state <= COMPUTE_G_GRAD;
                            sub_state <= 4'd0;
                        end
                    endcase
                end

                COMPUTE_G_GRAD: begin
                    case (sub_state)
                        4'd0: begin
                            // Backprop through discriminator to generator
                            // dL/dG = dL/dD * dD/dG
                            // For generator: we want to maximize D(G(z))
                            // Gradient flows back through D to G

                            // Simplified: delta_g ≈ -error_g * sigmoid_deriv(d_fake)
                            temp_mult <= d_fake * (ONE - d_fake);
                            sub_state <= 4'd1;
                        end
                        4'd1: begin
                            d_fake_deriv <= temp_mult[FRAC_BITS +: DATA_WIDTH];
                            sub_state <= 4'd2;
                        end
                        4'd2: begin
                            // delta for generator output layer
                            temp_mult <= -error_g * d_fake_deriv;
                            sub_state <= 4'd3;
                        end
                        4'd3: begin
                            temp_result <= temp_mult[FRAC_BITS +: DATA_WIDTH];
                            sub_state <= 4'd4;
                        end
                        4'd4: begin
                            // dW_g2[0] = delta * g_h0
                            temp_mult <= temp_result * g_h0;
                            sub_state <= 4'd5;
                        end
                        4'd5: begin
                            dW_g2_0 <= (temp_mult[FRAC_BITS +: DATA_WIDTH] * lr) >>> FRAC_BITS;
                            temp_mult <= temp_result * g_h1;
                            sub_state <= 4'd6;
                        end
                        4'd6: begin
                            dW_g2_1 <= (temp_mult[FRAC_BITS +: DATA_WIDTH] * lr) >>> FRAC_BITS;
                            temp_mult <= temp_result * g_h2;
                            sub_state <= 4'd7;
                        end
                        4'd7: begin
                            dW_g2_2 <= (temp_mult[FRAC_BITS +: DATA_WIDTH] * lr) >>> FRAC_BITS;
                            state <= DONE_STATE;
                            sub_state <= 4'd0;
                        end
                    endcase
                end

                DONE_STATE: begin
                    done <= 1'b1;
                    busy <= 1'b0;
                    update_d <= 1'b0;
                    update_g <= 1'b0;
                    state <= IDLE;
                end

                default: state <= IDLE;
            endcase
        end
    end

endmodule

//==============================================================================
// Sigmoid Derivative Module
// Computes σ'(x) = σ(x) * (1 - σ(x)) = y * (1 - y)
// where y is the sigmoid output (already computed)
//==============================================================================

module sigmoid_derivative #(
    parameter DATA_WIDTH = 16,
    parameter FRAC_BITS = 10
)(
    input  wire signed [DATA_WIDTH-1:0] y,    // Sigmoid output
    output wire signed [DATA_WIDTH-1:0] dy    // Sigmoid derivative
);

    localparam signed [DATA_WIDTH-1:0] ONE = 16'sd1024;  // 1.0 in Q6.10

    wire signed [31:0] temp;
    wire signed [DATA_WIDTH-1:0] one_minus_y;

    assign one_minus_y = ONE - y;
    assign temp = y * one_minus_y;
    assign dy = temp[FRAC_BITS +: DATA_WIDTH];

endmodule
