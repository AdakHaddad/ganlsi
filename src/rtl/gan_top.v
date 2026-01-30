//==============================================================================
// GAN Top Module - Verilog-2001
// Complete Training System for Basys 3
// 29th LSI Design Contest - Level 4
//==============================================================================

module gan_top (
    input  wire        clk,
    input  wire        rst_n,

    // Control buttons
    input  wire        btn_train,      // Start training (BTNU)
    input  wire        btn_generate,   // Generate image (BTNL)

    // UART
    input  wire        uart_rx,
    output wire        uart_tx,

    // Status LEDs
    output wire [15:0] led,

    // 7-segment display
    output reg  [6:0]  seg,
    output reg  [3:0]  an
);

    //--------------------------------------------------------------------------
    // Parameters
    //--------------------------------------------------------------------------
    parameter DATA_WIDTH = 16;
    parameter FRAC_BITS = 8;

    //--------------------------------------------------------------------------
    // Internal Signals
    //--------------------------------------------------------------------------

    // Generator signals
    reg         g_start;
    reg  signed [15:0] g_z0, g_z1;
    wire signed [15:0] g_x0, g_x1, g_x2, g_x3, g_x4, g_x5, g_x6, g_x7, g_x8;
    wire        g_done;
    wire signed [15:0] g_hz2_0, g_hz2_1, g_hz2_2;
    wire signed [15:0] g_ha2_0, g_ha2_1, g_ha2_2;
    wire signed [15:0] g_oz3_0, g_oz3_1, g_oz3_2, g_oz3_3, g_oz3_4;
    wire signed [15:0] g_oz3_5, g_oz3_6, g_oz3_7, g_oz3_8;

    // Discriminator signals
    reg         d_start;
    reg  signed [15:0] d_x0, d_x1, d_x2, d_x3, d_x4, d_x5, d_x6, d_x7, d_x8;
    wire signed [15:0] d_y;
    wire        d_done;
    wire signed [15:0] d_z2_0, d_z2_1, d_z2_2;
    wire signed [15:0] d_a2_0, d_a2_1, d_a2_2;
    wire signed [15:0] d_z3;

    // Real image (cross pattern in Q8.8)
    wire signed [15:0] x_real_0 = 16'sd0;
    wire signed [15:0] x_real_1 = 16'sd256;
    wire signed [15:0] x_real_2 = 16'sd0;
    wire signed [15:0] x_real_3 = 16'sd256;
    wire signed [15:0] x_real_4 = 16'sd256;
    wire signed [15:0] x_real_5 = 16'sd256;
    wire signed [15:0] x_real_6 = 16'sd0;
    wire signed [15:0] x_real_7 = 16'sd256;
    wire signed [15:0] x_real_8 = 16'sd0;

    //--------------------------------------------------------------------------
    // State Machine
    //--------------------------------------------------------------------------
    parameter [3:0] IDLE            = 4'd0;
    parameter [3:0] TRAIN_D_REAL    = 4'd1;
    parameter [3:0] WAIT_D_REAL     = 4'd2;
    parameter [3:0] TRAIN_G_FWD     = 4'd3;
    parameter [3:0] WAIT_G_FWD      = 4'd4;
    parameter [3:0] TRAIN_D_FAKE    = 4'd5;
    parameter [3:0] WAIT_D_FAKE     = 4'd6;
    parameter [3:0] UPDATE_WEIGHTS  = 4'd7;
    parameter [3:0] GENERATE        = 4'd8;
    parameter [3:0] WAIT_GENERATE   = 4'd9;
    parameter [3:0] DONE            = 4'd10;

    reg [3:0] state;
    reg [15:0] epoch_count;
    reg [15:0] max_epochs;

    //--------------------------------------------------------------------------
    // LFSR Random Number Generator
    //--------------------------------------------------------------------------
    reg [15:0] lfsr;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            lfsr <= 16'hACE1;
        end else begin
            lfsr <= {lfsr[14:0], lfsr[15] ^ lfsr[13] ^ lfsr[12] ^ lfsr[10]};
        end
    end

    //--------------------------------------------------------------------------
    // Button Synchronization and Edge Detection
    //--------------------------------------------------------------------------
    reg btn_train_sync, btn_train_prev;
    reg btn_gen_sync, btn_gen_prev;
    wire train_trigger, gen_trigger;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            btn_train_sync <= 1'b0;
            btn_train_prev <= 1'b0;
            btn_gen_sync <= 1'b0;
            btn_gen_prev <= 1'b0;
        end else begin
            btn_train_sync <= btn_train;
            btn_train_prev <= btn_train_sync;
            btn_gen_sync <= btn_generate;
            btn_gen_prev <= btn_gen_sync;
        end
    end

    assign train_trigger = btn_train_sync & ~btn_train_prev;
    assign gen_trigger = btn_gen_sync & ~btn_gen_prev;

    //--------------------------------------------------------------------------
    // Generator Instance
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
    // Discriminator Instance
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
    // Main FSM
    //--------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE;
            epoch_count <= 16'd0;
            max_epochs <= 16'd100;
            g_start <= 1'b0;
            d_start <= 1'b0;
            g_z0 <= 16'd0;
            g_z1 <= 16'd0;
            d_x0 <= 16'd0; d_x1 <= 16'd0; d_x2 <= 16'd0;
            d_x3 <= 16'd0; d_x4 <= 16'd0; d_x5 <= 16'd0;
            d_x6 <= 16'd0; d_x7 <= 16'd0; d_x8 <= 16'd0;
        end else begin
            // Defaults
            g_start <= 1'b0;
            d_start <= 1'b0;

            case (state)
                IDLE: begin
                    if (train_trigger) begin
                        state <= TRAIN_D_REAL;
                        epoch_count <= 16'd0;
                    end else if (gen_trigger) begin
                        state <= GENERATE;
                    end
                end

                // Train discriminator on real image
                TRAIN_D_REAL: begin
                    d_x0 <= x_real_0; d_x1 <= x_real_1; d_x2 <= x_real_2;
                    d_x3 <= x_real_3; d_x4 <= x_real_4; d_x5 <= x_real_5;
                    d_x6 <= x_real_6; d_x7 <= x_real_7; d_x8 <= x_real_8;
                    d_start <= 1'b1;
                    state <= WAIT_D_REAL;
                end

                WAIT_D_REAL: begin
                    if (d_done) begin
                        state <= TRAIN_G_FWD;
                    end
                end

                // Generate fake image
                TRAIN_G_FWD: begin
                    g_z0 <= lfsr[15:0];
                    g_z1 <= {lfsr[7:0], lfsr[15:8]};
                    g_start <= 1'b1;
                    state <= WAIT_G_FWD;
                end

                WAIT_G_FWD: begin
                    if (g_done) begin
                        state <= TRAIN_D_FAKE;
                    end
                end

                // Train discriminator on fake image
                TRAIN_D_FAKE: begin
                    d_x0 <= g_x0; d_x1 <= g_x1; d_x2 <= g_x2;
                    d_x3 <= g_x3; d_x4 <= g_x4; d_x5 <= g_x5;
                    d_x6 <= g_x6; d_x7 <= g_x7; d_x8 <= g_x8;
                    d_start <= 1'b1;
                    state <= WAIT_D_FAKE;
                end

                WAIT_D_FAKE: begin
                    if (d_done) begin
                        state <= UPDATE_WEIGHTS;
                    end
                end

                // Update weights (simplified - increment epoch)
                UPDATE_WEIGHTS: begin
                    epoch_count <= epoch_count + 16'd1;
                    if (epoch_count >= max_epochs - 1) begin
                        state <= DONE;
                    end else begin
                        state <= TRAIN_D_REAL;
                    end
                end

                // Generate mode
                GENERATE: begin
                    g_z0 <= lfsr[15:0];
                    g_z1 <= {lfsr[7:0], lfsr[15:8]};
                    g_start <= 1'b1;
                    state <= WAIT_GENERATE;
                end

                WAIT_GENERATE: begin
                    if (g_done) begin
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
    // LED Status
    //--------------------------------------------------------------------------
    assign led[15:12] = state;
    assign led[11:0] = epoch_count[11:0];

    //--------------------------------------------------------------------------
    // 7-Segment Display
    //--------------------------------------------------------------------------
    reg [16:0] refresh_counter;
    wire [1:0] digit_sel;
    reg [3:0] hex_digit;

    always @(posedge clk) begin
        refresh_counter <= refresh_counter + 17'd1;
    end

    assign digit_sel = refresh_counter[16:15];

    always @(*) begin
        case (digit_sel)
            2'd0: begin
                an = 4'b1110;
                hex_digit = d_y[3:0];
            end
            2'd1: begin
                an = 4'b1101;
                hex_digit = d_y[7:4];
            end
            2'd2: begin
                an = 4'b1011;
                hex_digit = d_y[11:8];
            end
            2'd3: begin
                an = 4'b0111;
                hex_digit = d_y[15:12];
            end
            default: begin
                an = 4'b1111;
                hex_digit = 4'd0;
            end
        endcase
    end

    // 7-segment decoder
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
    // UART (directly tie off for now)
    //--------------------------------------------------------------------------
    assign uart_tx = 1'b1;

endmodule
