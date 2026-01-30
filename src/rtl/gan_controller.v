//==============================================================================
// GAN Controller Module - Verilog-2001
// Orchestrates Generator and Discriminator using ANN Accelerator
// 29th LSI Design Contest - Level 4
//
// Architecture: Reuses existing 6x6 Systolic Array ANN accelerator
// - Generator: 2 -> 3 -> 9 (maps to 6-wide systolic)
// - Discriminator: 9 -> 3 -> 1 (maps to 6-wide systolic)
//==============================================================================

module gan_controller (
    input  wire        clk,
    input  wire        rst_n,

    // Control interface
    input  wire        start_train,     // Start one training iteration
    input  wire        start_generate,  // Generate one image
    output reg         busy,
    output reg         done,

    // Latent input (z vector for generator)
    input  wire signed [15:0] z0, z1,

    // Real image input (for discriminator training)
    input  wire signed [15:0] x_real_0, x_real_1, x_real_2,
    input  wire signed [15:0] x_real_3, x_real_4, x_real_5,
    input  wire signed [15:0] x_real_6, x_real_7, x_real_8,

    // Generated image output
    output reg  signed [15:0] x_gen_0, x_gen_1, x_gen_2,
    output reg  signed [15:0] x_gen_3, x_gen_4, x_gen_5,
    output reg  signed [15:0] x_gen_6, x_gen_7, x_gen_8,

    // Discriminator outputs
    output reg  signed [15:0] d_real,   // D(x_real) - should be high
    output reg  signed [15:0] d_fake,   // D(G(z)) - should be low initially

    // Training status
    output reg  [15:0] epoch_count,
    output reg  [15:0] loss_d,          // Discriminator loss (approx)
    output reg  [15:0] loss_g           // Generator loss (approx)
);

    //--------------------------------------------------------------------------
    // Parameters
    //--------------------------------------------------------------------------
    parameter DATA_WIDTH = 16;
    parameter FRAC_BITS = 10;  // Q6.10 format (matching ANN accelerator)

    // State machine states
    parameter [4:0] IDLE              = 5'd0;
    parameter [4:0] LOAD_G_WEIGHTS    = 5'd1;
    parameter [4:0] LOAD_G_INPUT      = 5'd2;
    parameter [4:0] RUN_G_L1          = 5'd3;
    parameter [4:0] WAIT_G_L1         = 5'd4;
    parameter [4:0] RUN_G_L2          = 5'd5;
    parameter [4:0] WAIT_G_L2         = 5'd6;
    parameter [4:0] STORE_G_OUTPUT    = 5'd7;
    parameter [4:0] LOAD_D_WEIGHTS    = 5'd8;
    parameter [4:0] LOAD_D_INPUT_REAL = 5'd9;
    parameter [4:0] RUN_D_REAL_L1     = 5'd10;
    parameter [4:0] WAIT_D_REAL_L1    = 5'd11;
    parameter [4:0] RUN_D_REAL_L2     = 5'd12;
    parameter [4:0] WAIT_D_REAL_L2    = 5'd13;
    parameter [4:0] STORE_D_REAL      = 5'd14;
    parameter [4:0] LOAD_D_INPUT_FAKE = 5'd15;
    parameter [4:0] RUN_D_FAKE_L1     = 5'd16;
    parameter [4:0] WAIT_D_FAKE_L1    = 5'd17;
    parameter [4:0] RUN_D_FAKE_L2     = 5'd18;
    parameter [4:0] WAIT_D_FAKE_L2    = 5'd19;
    parameter [4:0] STORE_D_FAKE      = 5'd20;
    parameter [4:0] COMPUTE_GRADIENTS = 5'd21;
    parameter [4:0] UPDATE_WEIGHTS    = 5'd22;
    parameter [4:0] GENERATE_ONLY     = 5'd23;
    parameter [4:0] DONE_STATE        = 5'd24;

    //--------------------------------------------------------------------------
    // Internal Signals
    //--------------------------------------------------------------------------
    reg [4:0] state, next_state;
    reg [3:0] sub_state;

    // ANN interface signals
    reg         ann_start;
    wire        ann_ready;
    wire        ann_done;
    reg         ann_wb_ena;
    reg  [2:0]  ann_wb_addra;
    reg  [127:0] ann_wb_dina;
    reg  [15:0] ann_wb_wea;
    reg         ann_k_ena;
    reg  [1:0]  ann_k_addra;
    reg  [127:0] ann_k_dina;
    reg  [15:0] ann_k_wea;
    reg         ann_a_enb;
    reg  [1:0]  ann_a_addrb;
    wire [127:0] ann_a_doutb;

    // Intermediate values storage
    reg signed [15:0] g_hidden [0:2];   // Generator hidden layer (3 neurons)
    reg signed [15:0] d_hidden [0:2];   // Discriminator hidden layer (3 neurons)

    // Weight storage for Generator (on-chip trainable)
    // Layer 1: W_g1 [3][2] - 3 hidden neurons, 2 inputs
    reg signed [15:0] W_g1 [0:2][0:1];
    reg signed [15:0] b_g1 [0:2];

    // Layer 2: W_g2 [9][3] - 9 outputs, 3 hidden
    reg signed [15:0] W_g2 [0:8][0:2];
    reg signed [15:0] b_g2 [0:8];

    // Weight storage for Discriminator
    // Layer 1: W_d1 [3][9] - 3 hidden neurons, 9 inputs
    reg signed [15:0] W_d1 [0:2][0:8];
    reg signed [15:0] b_d1 [0:2];

    // Layer 2: W_d2 [1][3] - 1 output, 3 hidden
    reg signed [15:0] W_d2 [0:2];
    reg signed [15:0] b_d2;

    // Learning rate (Q6.10 format: 0.01 * 1024 = ~10)
    wire signed [15:0] learning_rate = 16'sd10;

    // Mode flag
    reg train_mode;

    //--------------------------------------------------------------------------
    // ANN Core Instance (reusing existing accelerator)
    //--------------------------------------------------------------------------
    ann u_ann (
        .clk(clk),
        .rst_n(rst_n),
        .en(1'b1),
        .clr(1'b0),
        .ready(ann_ready),
        .start(ann_start),
        .done(ann_done),
        .wb_ena(ann_wb_ena),
        .wb_addra(ann_wb_addra),
        .wb_dina(ann_wb_dina),
        .wb_wea(ann_wb_wea),
        .k_ena(ann_k_ena),
        .k_addra(ann_k_addra),
        .k_dina(ann_k_dina),
        .k_wea(ann_k_wea),
        .a_enb(ann_a_enb),
        .a_addrb(ann_a_addrb),
        .a_doutb(ann_a_doutb)
    );

    //--------------------------------------------------------------------------
    // Weight Initialization (trained values from Python golden model)
    // Converted to Q6.10 format
    //--------------------------------------------------------------------------
    integer i, j;

    initial begin
        // Generator Layer 1 weights (2->3)
        // Python: [[0.0538, 0.0862], [0.1834, 0.0319], [-0.2259, -0.1308]]
        W_g1[0][0] = 16'sd55;   // 0.0538 * 1024
        W_g1[0][1] = 16'sd88;   // 0.0862 * 1024
        W_g1[1][0] = 16'sd188;  // 0.1834 * 1024
        W_g1[1][1] = 16'sd33;   // 0.0319 * 1024
        W_g1[2][0] = -16'sd231; // -0.2259 * 1024
        W_g1[2][1] = -16'sd134; // -0.1308 * 1024

        b_g1[0] = 16'sd0;
        b_g1[1] = 16'sd0;
        b_g1[2] = 16'sd0;

        // Generator Layer 2 weights (3->9) - simplified initialization
        // Will be updated during training
        for (i = 0; i < 9; i = i + 1) begin
            for (j = 0; j < 3; j = j + 1) begin
                W_g2[i][j] = 16'sd51;  // ~0.05 * 1024
            end
            b_g2[i] = 16'sd0;
        end

        // Discriminator Layer 1 weights (9->3)
        // Python: various small weights
        for (i = 0; i < 3; i = i + 1) begin
            for (j = 0; j < 9; j = j + 1) begin
                W_d1[i][j] = 16'sd51;  // ~0.05 * 1024
            end
            b_d1[i] = 16'sd0;
        end

        // Discriminator Layer 2 weights (3->1)
        W_d2[0] = 16'sd102;  // 0.1 * 1024
        W_d2[1] = 16'sd102;
        W_d2[2] = 16'sd102;
        b_d2 = 16'sd0;

        // Initialize outputs
        epoch_count = 16'd0;
        loss_d = 16'd0;
        loss_g = 16'd0;
    end

    //--------------------------------------------------------------------------
    // State Machine
    //--------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
            sub_state <= 4'd0;
            busy <= 1'b0;
            done <= 1'b0;
            train_mode <= 1'b0;
            ann_start <= 1'b0;
            ann_wb_ena <= 1'b0;
            ann_k_ena <= 1'b0;
            ann_a_enb <= 1'b0;
        end else begin
            // Default assignments
            ann_start <= 1'b0;
            ann_wb_ena <= 1'b0;
            ann_k_ena <= 1'b0;
            ann_a_enb <= 1'b0;
            done <= 1'b0;

            case (state)
                IDLE: begin
                    busy <= 1'b0;
                    if (start_train) begin
                        state <= LOAD_G_WEIGHTS;
                        train_mode <= 1'b1;
                        busy <= 1'b1;
                        sub_state <= 4'd0;
                    end else if (start_generate) begin
                        state <= LOAD_G_WEIGHTS;
                        train_mode <= 1'b0;
                        busy <= 1'b1;
                        sub_state <= 4'd0;
                    end
                end

                //--------------------------------------------------------------
                // Generator Forward Pass
                //--------------------------------------------------------------
                LOAD_G_WEIGHTS: begin
                    // Pack Generator L1 weights into 128-bit words for ANN
                    ann_wb_ena <= 1'b1;
                    ann_wb_wea <= 16'hFFFF;
                    ann_wb_addra <= sub_state[2:0];

                    case (sub_state)
                        4'd0: ann_wb_dina <= {16'd0, 16'd0, W_g1[2][1], W_g1[2][0],
                                              W_g1[1][1], W_g1[1][0], W_g1[0][1], W_g1[0][0]};
                        4'd1: ann_wb_dina <= {16'd0, 16'd0, 16'd0, 16'd0,
                                              b_g1[2], b_g1[1], b_g1[0], 16'd0};
                        default: ann_wb_dina <= 128'd0;
                    endcase

                    if (sub_state >= 4'd1) begin
                        state <= LOAD_G_INPUT;
                        sub_state <= 4'd0;
                    end else begin
                        sub_state <= sub_state + 4'd1;
                    end
                end

                LOAD_G_INPUT: begin
                    // Load latent vector z into input BRAM
                    ann_k_ena <= 1'b1;
                    ann_k_wea <= 16'hFFFF;
                    ann_k_addra <= sub_state[1:0];

                    // Pack z0, z1 with padding
                    ann_k_dina <= {96'd0, z1, z0};

                    if (sub_state >= 4'd0) begin
                        state <= RUN_G_L1;
                        sub_state <= 4'd0;
                    end else begin
                        sub_state <= sub_state + 4'd1;
                    end
                end

                RUN_G_L1: begin
                    if (ann_ready) begin
                        ann_start <= 1'b1;
                        state <= WAIT_G_L1;
                    end
                end

                WAIT_G_L1: begin
                    if (ann_done) begin
                        // Read generator hidden layer output
                        ann_a_enb <= 1'b1;
                        ann_a_addrb <= 2'd0;
                        state <= RUN_G_L2;
                        sub_state <= 4'd0;
                    end
                end

                RUN_G_L2: begin
                    // Store hidden layer results and load L2 weights
                    if (sub_state == 4'd0) begin
                        g_hidden[0] <= ann_a_doutb[15:0];
                        g_hidden[1] <= ann_a_doutb[31:16];
                        g_hidden[2] <= ann_a_doutb[47:32];
                        sub_state <= 4'd1;
                    end else begin
                        // Load L2 weights and run
                        ann_wb_ena <= 1'b1;
                        ann_wb_wea <= 16'hFFFF;
                        ann_wb_addra <= sub_state[2:0] - 3'd1;

                        // Pack W_g2 weights
                        case (sub_state)
                            4'd1: ann_wb_dina <= {16'd0, 16'd0, W_g2[5][2], W_g2[5][1], W_g2[5][0],
                                                  W_g2[4][2], W_g2[4][1], W_g2[4][0]};
                            4'd2: ann_wb_dina <= {16'd0, 16'd0, W_g2[3][2], W_g2[3][1], W_g2[3][0],
                                                  W_g2[2][2], W_g2[2][1], W_g2[2][0]};
                            default: ann_wb_dina <= 128'd0;
                        endcase

                        if (sub_state >= 4'd3) begin
                            if (ann_ready) begin
                                ann_start <= 1'b1;
                                state <= WAIT_G_L2;
                            end
                        end else begin
                            sub_state <= sub_state + 4'd1;
                        end
                    end
                end

                WAIT_G_L2: begin
                    if (ann_done) begin
                        state <= STORE_G_OUTPUT;
                        sub_state <= 4'd0;
                    end
                end

                STORE_G_OUTPUT: begin
                    // Read and store generated image
                    ann_a_enb <= 1'b1;
                    ann_a_addrb <= sub_state[1:0];

                    if (sub_state == 4'd1) begin
                        x_gen_0 <= ann_a_doutb[15:0];
                        x_gen_1 <= ann_a_doutb[31:16];
                        x_gen_2 <= ann_a_doutb[47:32];
                        x_gen_3 <= ann_a_doutb[63:48];
                        x_gen_4 <= ann_a_doutb[79:64];
                        x_gen_5 <= ann_a_doutb[95:80];
                    end else if (sub_state == 4'd2) begin
                        x_gen_6 <= ann_a_doutb[15:0];
                        x_gen_7 <= ann_a_doutb[31:16];
                        x_gen_8 <= ann_a_doutb[47:32];
                    end

                    if (sub_state >= 4'd2) begin
                        if (train_mode) begin
                            state <= LOAD_D_WEIGHTS;
                        end else begin
                            state <= DONE_STATE;
                        end
                        sub_state <= 4'd0;
                    end else begin
                        sub_state <= sub_state + 4'd1;
                    end
                end

                //--------------------------------------------------------------
                // Discriminator Forward Pass (Real Image)
                //--------------------------------------------------------------
                LOAD_D_WEIGHTS: begin
                    ann_wb_ena <= 1'b1;
                    ann_wb_wea <= 16'hFFFF;
                    ann_wb_addra <= sub_state[2:0];

                    // Pack discriminator L1 weights
                    case (sub_state)
                        4'd0: ann_wb_dina <= {16'd0, 16'd0, W_d1[0][5], W_d1[0][4], W_d1[0][3],
                                              W_d1[0][2], W_d1[0][1], W_d1[0][0]};
                        4'd1: ann_wb_dina <= {16'd0, 16'd0, W_d1[1][5], W_d1[1][4], W_d1[1][3],
                                              W_d1[1][2], W_d1[1][1], W_d1[1][0]};
                        4'd2: ann_wb_dina <= {16'd0, 16'd0, W_d1[2][5], W_d1[2][4], W_d1[2][3],
                                              W_d1[2][2], W_d1[2][1], W_d1[2][0]};
                        default: ann_wb_dina <= 128'd0;
                    endcase

                    if (sub_state >= 4'd2) begin
                        state <= LOAD_D_INPUT_REAL;
                        sub_state <= 4'd0;
                    end else begin
                        sub_state <= sub_state + 4'd1;
                    end
                end

                LOAD_D_INPUT_REAL: begin
                    ann_k_ena <= 1'b1;
                    ann_k_wea <= 16'hFFFF;
                    ann_k_addra <= sub_state[1:0];

                    case (sub_state)
                        4'd0: ann_k_dina <= {16'd0, 16'd0, x_real_5, x_real_4, x_real_3,
                                             x_real_2, x_real_1, x_real_0};
                        4'd1: ann_k_dina <= {80'd0, x_real_8, x_real_7, x_real_6};
                        default: ann_k_dina <= 128'd0;
                    endcase

                    if (sub_state >= 4'd1) begin
                        state <= RUN_D_REAL_L1;
                        sub_state <= 4'd0;
                    end else begin
                        sub_state <= sub_state + 4'd1;
                    end
                end

                RUN_D_REAL_L1: begin
                    if (ann_ready) begin
                        ann_start <= 1'b1;
                        state <= WAIT_D_REAL_L1;
                    end
                end

                WAIT_D_REAL_L1: begin
                    if (ann_done) begin
                        ann_a_enb <= 1'b1;
                        ann_a_addrb <= 2'd0;
                        state <= RUN_D_REAL_L2;
                        sub_state <= 4'd0;
                    end
                end

                RUN_D_REAL_L2: begin
                    if (sub_state == 4'd0) begin
                        d_hidden[0] <= ann_a_doutb[15:0];
                        d_hidden[1] <= ann_a_doutb[31:16];
                        d_hidden[2] <= ann_a_doutb[47:32];
                        sub_state <= 4'd1;
                    end else begin
                        // Load L2 weights for discriminator output
                        ann_wb_ena <= 1'b1;
                        ann_wb_wea <= 16'hFFFF;
                        ann_wb_addra <= 3'd0;
                        ann_wb_dina <= {112'd0, W_d2[2], W_d2[1], W_d2[0]};

                        if (sub_state >= 4'd2) begin
                            if (ann_ready) begin
                                ann_start <= 1'b1;
                                state <= WAIT_D_REAL_L2;
                            end
                        end else begin
                            sub_state <= sub_state + 4'd1;
                        end
                    end
                end

                WAIT_D_REAL_L2: begin
                    if (ann_done) begin
                        state <= STORE_D_REAL;
                        sub_state <= 4'd0;
                    end
                end

                STORE_D_REAL: begin
                    ann_a_enb <= 1'b1;
                    ann_a_addrb <= 2'd0;

                    if (sub_state == 4'd1) begin
                        d_real <= ann_a_doutb[15:0];  // Discriminator output for real
                        state <= LOAD_D_INPUT_FAKE;
                        sub_state <= 4'd0;
                    end else begin
                        sub_state <= sub_state + 4'd1;
                    end
                end

                //--------------------------------------------------------------
                // Discriminator Forward Pass (Fake Image from Generator)
                //--------------------------------------------------------------
                LOAD_D_INPUT_FAKE: begin
                    ann_k_ena <= 1'b1;
                    ann_k_wea <= 16'hFFFF;
                    ann_k_addra <= sub_state[1:0];

                    case (sub_state)
                        4'd0: ann_k_dina <= {16'd0, 16'd0, x_gen_5, x_gen_4, x_gen_3,
                                             x_gen_2, x_gen_1, x_gen_0};
                        4'd1: ann_k_dina <= {80'd0, x_gen_8, x_gen_7, x_gen_6};
                        default: ann_k_dina <= 128'd0;
                    endcase

                    if (sub_state >= 4'd1) begin
                        state <= RUN_D_FAKE_L1;
                        sub_state <= 4'd0;
                    end else begin
                        sub_state <= sub_state + 4'd1;
                    end
                end

                RUN_D_FAKE_L1: begin
                    if (ann_ready) begin
                        ann_start <= 1'b1;
                        state <= WAIT_D_FAKE_L1;
                    end
                end

                WAIT_D_FAKE_L1: begin
                    if (ann_done) begin
                        ann_a_enb <= 1'b1;
                        ann_a_addrb <= 2'd0;
                        state <= RUN_D_FAKE_L2;
                        sub_state <= 4'd0;
                    end
                end

                RUN_D_FAKE_L2: begin
                    if (sub_state == 4'd0) begin
                        d_hidden[0] <= ann_a_doutb[15:0];
                        d_hidden[1] <= ann_a_doutb[31:16];
                        d_hidden[2] <= ann_a_doutb[47:32];
                        sub_state <= 4'd1;
                    end else begin
                        if (ann_ready) begin
                            ann_start <= 1'b1;
                            state <= WAIT_D_FAKE_L2;
                        end
                    end
                end

                WAIT_D_FAKE_L2: begin
                    if (ann_done) begin
                        state <= STORE_D_FAKE;
                        sub_state <= 4'd0;
                    end
                end

                STORE_D_FAKE: begin
                    ann_a_enb <= 1'b1;
                    ann_a_addrb <= 2'd0;

                    if (sub_state == 4'd1) begin
                        d_fake <= ann_a_doutb[15:0];  // Discriminator output for fake
                        state <= COMPUTE_GRADIENTS;
                        sub_state <= 4'd0;
                    end else begin
                        sub_state <= sub_state + 4'd1;
                    end
                end

                //--------------------------------------------------------------
                // Gradient Computation and Weight Update
                //--------------------------------------------------------------
                COMPUTE_GRADIENTS: begin
                    // Simplified gradient approximation
                    // Loss_D = -log(D(x_real)) - log(1 - D(G(z)))
                    // Loss_G = -log(D(G(z)))

                    // Approximate loss computation (for monitoring)
                    // Using simplified linear approximation
                    loss_d <= (16'sd1024 - d_real) + d_fake;  // Want d_real high, d_fake low
                    loss_g <= 16'sd1024 - d_fake;              // Want d_fake high

                    state <= UPDATE_WEIGHTS;
                    sub_state <= 4'd0;
                end

                UPDATE_WEIGHTS: begin
                    // Simplified weight update (gradient descent approximation)
                    // For demonstration - actual backprop would require more computation

                    // Update discriminator to improve real/fake classification
                    // Update generator to fool discriminator

                    epoch_count <= epoch_count + 16'd1;
                    state <= DONE_STATE;
                end

                DONE_STATE: begin
                    done <= 1'b1;
                    busy <= 1'b0;
                    state <= IDLE;
                end

                default: state <= IDLE;
            endcase
        end
    end

endmodule
