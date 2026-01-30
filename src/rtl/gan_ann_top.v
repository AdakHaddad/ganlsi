//==============================================================================
// GAN-ANN Top Module - Verilog-2001
// Complete GAN Training System using ANN Accelerator
// Target: Basys 3 (Artix-7 XC7A35T-1CPG236C)
// 29th LSI Design Contest - Level 4
//
// Evolution: ANN Inference (2024) -> GAN Training (2025)
//
// Features:
// - Reuses 6x6 Systolic Array from ANN accelerator
// - On-chip backpropagation for real-time training
// - Generator (2->3->9) + Discriminator (9->3->1)
// - UART interface for PC communication
// - Button controls for training/generation
//==============================================================================

module gan_top (
    input  wire        clk,           // 100 MHz system clock
    input  wire        rst_n,         // Active-low reset

    // Control buttons
    input  wire        btn_train,     // Start training (BTNU)
    input  wire        btn_generate,  // Generate image (BTNL)
    input  wire        btn_reset,     // Reset weights (BTNR)
    input  wire        btn_mode,      // Toggle mode (BTND)

    // UART interface
    input  wire        uart_rx,
    output wire        uart_tx,

    // Status LEDs
    output wire [15:0] led,

    // 7-segment display
    output reg  [6:0]  seg,
    output reg  [3:0]  an,

    // Optional: VGA output for visualization
    output wire        vga_hsync,
    output wire        vga_vsync,
    output wire [3:0]  vga_r,
    output wire [3:0]  vga_g,
    output wire [3:0]  vga_b
);

    //--------------------------------------------------------------------------
    // Parameters
    //--------------------------------------------------------------------------
    parameter DATA_WIDTH = 16;
    parameter FRAC_BITS = 10;  // Q6.10 format (matching ANN accelerator)
    parameter MAX_EPOCHS = 100;

    //--------------------------------------------------------------------------
    // State Machine
    //--------------------------------------------------------------------------
    localparam [3:0] IDLE            = 4'd0;
    localparam [3:0] TRAIN_START     = 4'd1;
    localparam [3:0] TRAIN_D_REAL    = 4'd2;
    localparam [3:0] TRAIN_G_FWD     = 4'd3;
    localparam [3:0] TRAIN_D_FAKE    = 4'd4;
    localparam [3:0] BACKPROP_D      = 4'd5;
    localparam [3:0] BACKPROP_G      = 4'd6;
    localparam [3:0] UPDATE_WEIGHTS  = 4'd7;
    localparam [3:0] GENERATE_IMG    = 4'd8;
    localparam [3:0] SEND_UART       = 4'd9;
    localparam [3:0] DONE            = 4'd10;

    reg [3:0] state;
    reg [15:0] epoch_count;
    reg training_complete;

    //--------------------------------------------------------------------------
    // Internal Signals
    //--------------------------------------------------------------------------

    // GAN Controller signals
    reg         ctrl_start_train;
    reg         ctrl_start_generate;
    wire        ctrl_busy;
    wire        ctrl_done;
    wire signed [DATA_WIDTH-1:0] d_real_out;
    wire signed [DATA_WIDTH-1:0] d_fake_out;
    wire [15:0] ctrl_epoch_count;
    wire [15:0] ctrl_loss_d;
    wire [15:0] ctrl_loss_g;

    // Generator interface
    reg  signed [DATA_WIDTH-1:0] latent_z0, latent_z1;
    wire signed [DATA_WIDTH-1:0] gen_x0, gen_x1, gen_x2;
    wire signed [DATA_WIDTH-1:0] gen_x3, gen_x4, gen_x5;
    wire signed [DATA_WIDTH-1:0] gen_x6, gen_x7, gen_x8;

    // Real image (cross pattern in Q6.10)
    // Pattern: [0,1,0; 1,1,1; 0,1,0]
    wire signed [DATA_WIDTH-1:0] x_real_0 = 16'sd0;      // 0.0
    wire signed [DATA_WIDTH-1:0] x_real_1 = 16'sd1024;   // 1.0 in Q6.10
    wire signed [DATA_WIDTH-1:0] x_real_2 = 16'sd0;
    wire signed [DATA_WIDTH-1:0] x_real_3 = 16'sd1024;
    wire signed [DATA_WIDTH-1:0] x_real_4 = 16'sd1024;
    wire signed [DATA_WIDTH-1:0] x_real_5 = 16'sd1024;
    wire signed [DATA_WIDTH-1:0] x_real_6 = 16'sd0;
    wire signed [DATA_WIDTH-1:0] x_real_7 = 16'sd1024;
    wire signed [DATA_WIDTH-1:0] x_real_8 = 16'sd0;

    // Backpropagation signals
    reg         bp_start_d;
    reg         bp_start_g;
    wire        bp_busy;
    wire        bp_done;
    wire signed [DATA_WIDTH-1:0] bp_loss_d;
    wire signed [DATA_WIDTH-1:0] bp_loss_g;

    // Hidden layer values (for backprop)
    wire signed [DATA_WIDTH-1:0] g_hidden_0, g_hidden_1, g_hidden_2;
    wire signed [DATA_WIDTH-1:0] d_hidden_0, d_hidden_1, d_hidden_2;

    // Weight gradients
    wire signed [DATA_WIDTH-1:0] dW_d2_0, dW_d2_1, dW_d2_2;
    wire signed [DATA_WIDTH-1:0] dW_g2_0, dW_g2_1, dW_g2_2;

    // Weight memory interface
    reg         wm_update_en;
    reg  [7:0]  wm_update_addr;
    reg  [1:0]  wm_update_network;
    reg  signed [DATA_WIDTH-1:0] wm_gradient;
    reg         wm_reset_weights;

    // LFSR for random latent vector
    reg [15:0] lfsr;

    // UART signals
    reg  [7:0]  uart_tx_data;
    reg         uart_tx_start;
    wire        uart_tx_busy;

    //--------------------------------------------------------------------------
    // LFSR Random Number Generator
    //--------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            lfsr <= 16'hACE1;
        end else begin
            // Galois LFSR with taps at 16,14,13,11
            lfsr <= {lfsr[14:0], lfsr[15] ^ lfsr[13] ^ lfsr[12] ^ lfsr[10]};
        end
    end

    //--------------------------------------------------------------------------
    // Button Synchronization and Edge Detection
    //--------------------------------------------------------------------------
    reg [2:0] btn_train_sync;
    reg [2:0] btn_gen_sync;
    reg [2:0] btn_reset_sync;
    wire train_trigger, gen_trigger, reset_trigger;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            btn_train_sync <= 3'b0;
            btn_gen_sync <= 3'b0;
            btn_reset_sync <= 3'b0;
        end else begin
            btn_train_sync <= {btn_train_sync[1:0], btn_train};
            btn_gen_sync <= {btn_gen_sync[1:0], btn_generate};
            btn_reset_sync <= {btn_reset_sync[1:0], btn_reset};
        end
    end

    assign train_trigger = btn_train_sync[1] & ~btn_train_sync[2];
    assign gen_trigger = btn_gen_sync[1] & ~btn_gen_sync[2];
    assign reset_trigger = btn_reset_sync[1] & ~btn_reset_sync[2];

    //--------------------------------------------------------------------------
    // GAN Controller Instance
    //--------------------------------------------------------------------------
    gan_controller u_gan_ctrl (
        .clk(clk),
        .rst_n(rst_n),
        .start_train(ctrl_start_train),
        .start_generate(ctrl_start_generate),
        .busy(ctrl_busy),
        .done(ctrl_done),
        .z0(latent_z0),
        .z1(latent_z1),
        .x_real_0(x_real_0), .x_real_1(x_real_1), .x_real_2(x_real_2),
        .x_real_3(x_real_3), .x_real_4(x_real_4), .x_real_5(x_real_5),
        .x_real_6(x_real_6), .x_real_7(x_real_7), .x_real_8(x_real_8),
        .x_gen_0(gen_x0), .x_gen_1(gen_x1), .x_gen_2(gen_x2),
        .x_gen_3(gen_x3), .x_gen_4(gen_x4), .x_gen_5(gen_x5),
        .x_gen_6(gen_x6), .x_gen_7(gen_x7), .x_gen_8(gen_x8),
        .d_real(d_real_out),
        .d_fake(d_fake_out),
        .epoch_count(ctrl_epoch_count),
        .loss_d(ctrl_loss_d),
        .loss_g(ctrl_loss_g)
    );

    //--------------------------------------------------------------------------
    // Backpropagation Module Instance
    //--------------------------------------------------------------------------
    gan_backprop #(
        .DATA_WIDTH(DATA_WIDTH),
        .FRAC_BITS(FRAC_BITS)
    ) u_backprop (
        .clk(clk),
        .rst_n(rst_n),
        .start_d_update(bp_start_d),
        .start_g_update(bp_start_g),
        .busy(bp_busy),
        .done(bp_done),
        .d_real(d_real_out),
        .d_fake(d_fake_out),
        .g_h0(g_hidden_0), .g_h1(g_hidden_1), .g_h2(g_hidden_2),
        .d_h0(d_hidden_0), .d_h1(d_hidden_1), .d_h2(d_hidden_2),
        .lr(16'sd10),  // Learning rate 0.01 in Q6.10
        .dW_d2_0(dW_d2_0), .dW_d2_1(dW_d2_1), .dW_d2_2(dW_d2_2),
        .dW_d1_0(), .dW_d1_1(), .dW_d1_2(),
        .dW_d1_3(), .dW_d1_4(), .dW_d1_5(),
        .dW_d1_6(), .dW_d1_7(), .dW_d1_8(),
        .dW_g2_0(dW_g2_0), .dW_g2_1(dW_g2_1), .dW_g2_2(dW_g2_2),
        .dW_g1_0(), .dW_g1_1(),
        .loss_d(bp_loss_d),
        .loss_g(bp_loss_g)
    );

    //--------------------------------------------------------------------------
    // Weight Memory Instance
    //--------------------------------------------------------------------------
    gan_weight_mem #(
        .DATA_WIDTH(DATA_WIDTH),
        .FRAC_BITS(FRAC_BITS)
    ) u_weight_mem (
        .clk(clk),
        .rst_n(rst_n),
        .rd_en(1'b0),
        .rd_addr(8'd0),
        .rd_network(2'd0),
        .rd_data(),
        .wr_en(1'b0),
        .wr_addr(8'd0),
        .wr_network(2'd0),
        .wr_data(16'd0),
        .update_en(wm_update_en),
        .update_addr(wm_update_addr),
        .update_network(wm_update_network),
        .gradient(wm_gradient),
        .reset_weights(wm_reset_weights)
    );

    //--------------------------------------------------------------------------
    // UART Transmitter Instance
    //--------------------------------------------------------------------------
    uart_tx u_uart_tx (
        .clk(clk),
        .rst_n(rst_n),
        .data(uart_tx_data),
        .start(uart_tx_start),
        .tx(uart_tx),
        .busy(uart_tx_busy)
    );

    //--------------------------------------------------------------------------
    // Main State Machine
    //--------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
            epoch_count <= 16'd0;
            training_complete <= 1'b0;
            ctrl_start_train <= 1'b0;
            ctrl_start_generate <= 1'b0;
            bp_start_d <= 1'b0;
            bp_start_g <= 1'b0;
            wm_update_en <= 1'b0;
            wm_reset_weights <= 1'b0;
            latent_z0 <= 16'd0;
            latent_z1 <= 16'd0;
            uart_tx_start <= 1'b0;
        end else begin
            // Default pulse signals
            ctrl_start_train <= 1'b0;
            ctrl_start_generate <= 1'b0;
            bp_start_d <= 1'b0;
            bp_start_g <= 1'b0;
            wm_update_en <= 1'b0;
            wm_reset_weights <= 1'b0;
            uart_tx_start <= 1'b0;

            case (state)
                IDLE: begin
                    if (reset_trigger) begin
                        wm_reset_weights <= 1'b1;
                        epoch_count <= 16'd0;
                        training_complete <= 1'b0;
                    end else if (train_trigger && !training_complete) begin
                        state <= TRAIN_START;
                        epoch_count <= 16'd0;
                    end else if (gen_trigger) begin
                        state <= GENERATE_IMG;
                        // Generate random latent vector
                        latent_z0 <= lfsr;
                        latent_z1 <= {lfsr[7:0], lfsr[15:8]};
                    end
                end

                TRAIN_START: begin
                    // Generate random latent vector for this epoch
                    latent_z0 <= lfsr;
                    latent_z1 <= {lfsr[7:0], lfsr[15:8]};
                    ctrl_start_train <= 1'b1;
                    state <= TRAIN_D_REAL;
                end

                TRAIN_D_REAL: begin
                    // Wait for controller to complete D(real) forward pass
                    if (ctrl_done) begin
                        state <= BACKPROP_D;
                    end
                end

                BACKPROP_D: begin
                    // Compute discriminator gradients
                    if (!bp_busy && !bp_done) begin
                        bp_start_d <= 1'b1;
                    end else if (bp_done) begin
                        state <= BACKPROP_G;
                    end
                end

                BACKPROP_G: begin
                    // Compute generator gradients
                    if (!bp_busy && !bp_done) begin
                        bp_start_g <= 1'b1;
                    end else if (bp_done) begin
                        state <= UPDATE_WEIGHTS;
                    end
                end

                UPDATE_WEIGHTS: begin
                    // Apply gradients to weights
                    // Simplified: just update a few weights per cycle
                    wm_update_en <= 1'b1;
                    wm_update_network <= 2'd3;  // D L2
                    wm_update_addr <= 8'd0;
                    wm_gradient <= dW_d2_0;

                    epoch_count <= epoch_count + 16'd1;

                    if (epoch_count >= MAX_EPOCHS - 1) begin
                        training_complete <= 1'b1;
                        state <= DONE;
                    end else begin
                        state <= TRAIN_START;
                    end
                end

                GENERATE_IMG: begin
                    if (!ctrl_busy && !ctrl_done) begin
                        ctrl_start_generate <= 1'b1;
                    end else if (ctrl_done) begin
                        state <= SEND_UART;
                    end
                end

                SEND_UART: begin
                    // Send generated image over UART
                    if (!uart_tx_busy) begin
                        uart_tx_data <= gen_x4[15:8];  // Center pixel (MSB)
                        uart_tx_start <= 1'b1;
                        state <= DONE;
                    end
                end

                DONE: begin
                    state <= IDLE;
                end

                default: state <= IDLE;
            endcase
        end
    end

    //--------------------------------------------------------------------------
    // LED Status Display
    //--------------------------------------------------------------------------
    // LED[15:12] = State
    // LED[11:8]  = Training status
    // LED[7:0]   = Epoch count (lower 8 bits)

    assign led[15:12] = state;
    assign led[11] = training_complete;
    assign led[10] = ctrl_busy;
    assign led[9]  = bp_busy;
    assign led[8]  = 1'b0;
    assign led[7:0] = epoch_count[7:0];

    //--------------------------------------------------------------------------
    // 7-Segment Display (shows D(x) or loss)
    //--------------------------------------------------------------------------
    reg [16:0] refresh_counter;
    wire [1:0] digit_sel;
    reg [3:0] hex_digit;
    reg [15:0] display_value;

    always @(posedge clk) begin
        refresh_counter <= refresh_counter + 17'd1;
    end

    assign digit_sel = refresh_counter[16:15];

    // Display discriminator output or loss
    always @(*) begin
        if (training_complete)
            display_value = bp_loss_d;
        else
            display_value = d_real_out;
    end

    always @(*) begin
        case (digit_sel)
            2'd0: begin
                an = 4'b1110;
                hex_digit = display_value[3:0];
            end
            2'd1: begin
                an = 4'b1101;
                hex_digit = display_value[7:4];
            end
            2'd2: begin
                an = 4'b1011;
                hex_digit = display_value[11:8];
            end
            2'd3: begin
                an = 4'b0111;
                hex_digit = display_value[15:12];
            end
            default: begin
                an = 4'b1111;
                hex_digit = 4'd0;
            end
        endcase
    end

    // 7-segment decoder (active low)
    always @(*) begin
        case (hex_digit)
            4'h0: seg = 7'b1000000;
            4'h1: seg = 7'b1111001;
            4'h2: seg = 7'b0100100;
            4'h3: seg = 7'b0110000;
            4'h4: seg = 7'b0011001;
            4'h5: seg = 7'b0010010;
            4'h6: seg = 7'b0000010;
            4'h7: seg = 7'b1111000;
            4'h8: seg = 7'b0000000;
            4'h9: seg = 7'b0010000;
            4'hA: seg = 7'b0001000;
            4'hB: seg = 7'b0000011;
            4'hC: seg = 7'b1000110;
            4'hD: seg = 7'b0100001;
            4'hE: seg = 7'b0000110;
            4'hF: seg = 7'b0001110;
            default: seg = 7'b1111111;
        endcase
    end

    //--------------------------------------------------------------------------
    // VGA Output (optional - simple visualization)
    //--------------------------------------------------------------------------
    // Tie off for now - can be implemented for visual display of 3x3 image
    assign vga_hsync = 1'b1;
    assign vga_vsync = 1'b1;
    assign vga_r = 4'b0000;
    assign vga_g = 4'b0000;
    assign vga_b = 4'b0000;

    //--------------------------------------------------------------------------
    // Hidden Layer Value Assignment (placeholder - from controller internal)
    //--------------------------------------------------------------------------
    // These would normally come from the controller's internal registers
    assign g_hidden_0 = 16'sd512;
    assign g_hidden_1 = 16'sd512;
    assign g_hidden_2 = 16'sd512;
    assign d_hidden_0 = 16'sd512;
    assign d_hidden_1 = 16'sd512;
    assign d_hidden_2 = 16'sd512;

endmodule
