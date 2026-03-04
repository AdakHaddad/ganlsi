//==============================================================================
// Sprite GAN Top Module - Basys 3 Demo
// 8x8 Pixel Art Sprite Generator with Multi-Sprite Weight Bank
// Target: Basys 3 (Artix-7 XC7A35T-1CPG236C)
// 29th LSI Design Contest
//
// I/O:
//   SW[3:0]    -> latent vector (16 combinations)
//   SW[6:4]    -> sprite select (8 sprites)
//   BTNC       -> reset
//   BTNU       -> generate + send via UART
//   LED[15:0]  -> status + partial pixel display
//   UART TX    -> sends 64 pixel values to PC for visualization
//==============================================================================

module sprite_gan_top (
    input  wire        clk,           // 100 MHz system clock (W5)
    input  wire        rst,           // Active-high reset, center button (U18)
    input  wire [3:0]  z_in,          // Latent vector select (SW0-SW3)
    input  wire [2:0]  sprite_sel,    // Sprite select (SW4-SW6)
    input  wire        btn_gen,       // Generate button (BTNU - T18)
    output wire        uart_tx,       // UART transmit (A18)
    output reg  [15:0] led            // Status LEDs
);

    //--------------------------------------------------------------------------
    // Parameters
    //--------------------------------------------------------------------------
    parameter DATA_WIDTH = 16;
    parameter FRAC_BITS  = 8;
    parameter G_INPUT    = 4;
    parameter IMG_PIXELS = 64;

    //--------------------------------------------------------------------------
    // Reset / signal conditioning
    //--------------------------------------------------------------------------
    wire rst_n = ~rst;

    // Button synchronizer + edge detector for btn_gen
    reg [2:0] btn_sync;
    wire btn_pulse = btn_sync[1] & ~btn_sync[2];

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            btn_sync <= 3'b000;
        else
            btn_sync <= {btn_sync[1:0], btn_gen};
    end

    // Switch change detector (auto-generate on any switch change)
    reg [3:0] z_in_prev;
    reg [2:0] sprite_sel_prev;
    reg       sw_changed;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            z_in_prev       <= 4'b0000;
            sprite_sel_prev <= 3'b000;
            sw_changed      <= 1'b0;
        end else begin
            z_in_prev       <= z_in;
            sprite_sel_prev <= sprite_sel;
            sw_changed      <= (z_in != z_in_prev) || (sprite_sel != sprite_sel_prev);
        end
    end

    //--------------------------------------------------------------------------
    // Map switches to Q8.8 latent values
    // SW=0 -> -0.5 (Q8.8: -128),  SW=1 -> +0.5 (Q8.8: +128)
    //--------------------------------------------------------------------------
    wire signed [DATA_WIDTH-1:0] z_vec [0:G_INPUT-1];
    assign z_vec[0] = z_in[0] ? 16'sd128 : -16'sd128;
    assign z_vec[1] = z_in[1] ? 16'sd128 : -16'sd128;
    assign z_vec[2] = z_in[2] ? 16'sd128 : -16'sd128;
    assign z_vec[3] = z_in[3] ? 16'sd128 : -16'sd128;

    //--------------------------------------------------------------------------
    // Generator Instance
    //--------------------------------------------------------------------------
    wire signed [DATA_WIDTH-1:0] gen_pixels [0:IMG_PIXELS-1];
    wire gen_done;
    reg  gen_start;

    sprite_generator #(
        .DATA_WIDTH  (DATA_WIDTH),
        .FRAC_BITS   (FRAC_BITS),
        .G_INPUT     (G_INPUT),
        .G_HIDDEN    (16),
        .IMG_PIXELS  (IMG_PIXELS),
        .N_SPRITES   (8),
        .MEM_FILE_W2 ("sprite_w_g2.mem"),
        .MEM_FILE_B2 ("sprite_b_g2.mem"),
        .MEM_FILE_W3 ("sprite_w_g3.mem"),
        .MEM_FILE_B3 ("sprite_b_g3.mem")
    ) u_gen (
        .clk        (clk),
        .rst_n      (rst_n),
        .start      (gen_start),
        .sprite_sel (sprite_sel),
        .z_in       (z_vec),
        .pixels     (gen_pixels),
        .done       (gen_done)
    );

    //--------------------------------------------------------------------------
    // UART Transmitter
    //--------------------------------------------------------------------------
    reg  [7:0] tx_data;
    reg        tx_start;
    wire       tx_busy;

    uart_tx u_uart_tx (
        .clk   (clk),
        .rst_n (rst_n),
        .data  (tx_data),
        .start (tx_start),
        .tx    (uart_tx),
        .busy  (tx_busy)
    );

    // Detect tx_done as falling edge of busy
    reg tx_busy_prev;
    wire tx_done = tx_busy_prev & ~tx_busy;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            tx_busy_prev <= 1'b0;
        else
            tx_busy_prev <= tx_busy;
    end

    //--------------------------------------------------------------------------
    // Main State Machine
    //--------------------------------------------------------------------------
    localparam [3:0] ST_IDLE      = 4'd0,
                     ST_GENERATE  = 4'd1,
                     ST_WAIT_GEN  = 4'd2,
                     ST_SEND_HEADER = 4'd3,
                     ST_WAIT_HDR  = 4'd4,
                     ST_SEND_HI   = 4'd5,
                     ST_WAIT_HI   = 4'd6,
                     ST_SEND_LO   = 4'd7,
                     ST_WAIT_LO   = 4'd8,
                     ST_SEND_FOOTER = 4'd9,
                     ST_WAIT_FTR  = 4'd10,
                     ST_DONE      = 4'd11;

    reg [3:0] main_state;
    reg [6:0] pixel_idx;
    reg       init_done;

    // Latch pixels after generation
    reg signed [DATA_WIDTH-1:0] pixel_latch [0:IMG_PIXELS-1];
    integer k;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            main_state <= ST_IDLE;
            gen_start  <= 1'b0;
            tx_start   <= 1'b0;
            tx_data    <= 8'd0;
            pixel_idx  <= 7'd0;
            init_done  <= 1'b0;
            led        <= 16'd0;
            for (k = 0; k < IMG_PIXELS; k = k + 1)
                pixel_latch[k] <= 16'd0;
        end else begin
            gen_start <= 1'b0;
            tx_start  <= 1'b0;

            case (main_state)
                ST_IDLE: begin
                    led[15:12] <= 4'b0001;  // Status: idle
                    led[11:9]  <= sprite_sel; // Show selected sprite

                    // Start on button press, switch change, or initial boot
                    if (btn_pulse || sw_changed || !init_done) begin
                        main_state <= ST_GENERATE;
                        init_done  <= 1'b1;
                    end
                end

                ST_GENERATE: begin
                    led[15:12] <= 4'b0010;  // Status: generating
                    gen_start  <= 1'b1;
                    main_state <= ST_WAIT_GEN;
                end

                ST_WAIT_GEN: begin
                    if (gen_done) begin
                        // Latch all pixel outputs
                        for (k = 0; k < IMG_PIXELS; k = k + 1)
                            pixel_latch[k] <= gen_pixels[k];

                        // Update LED display (first 8 pixels thresholded)
                        led[7:0] <= {
                            (gen_pixels[7] > 16'sh0080),
                            (gen_pixels[6] > 16'sh0080),
                            (gen_pixels[5] > 16'sh0080),
                            (gen_pixels[4] > 16'sh0080),
                            (gen_pixels[3] > 16'sh0080),
                            (gen_pixels[2] > 16'sh0080),
                            (gen_pixels[1] > 16'sh0080),
                            (gen_pixels[0] > 16'sh0080)
                        };

                        main_state <= ST_SEND_HEADER;
                        pixel_idx  <= 7'd0;
                    end
                end

                // Send header byte (0xAA = start of frame)
                ST_SEND_HEADER: begin
                    led[15:12] <= 4'b0100;  // Status: sending
                    if (!tx_busy) begin
                        tx_data  <= 8'hAA;
                        tx_start <= 1'b1;
                        main_state <= ST_WAIT_HDR;
                    end
                end

                ST_WAIT_HDR: begin
                    if (tx_done)
                        main_state <= ST_SEND_HI;
                end

                // Send high byte of pixel[pixel_idx]
                ST_SEND_HI: begin
                    if (!tx_busy) begin
                        tx_data  <= pixel_latch[pixel_idx][15:8];
                        tx_start <= 1'b1;
                        main_state <= ST_WAIT_HI;
                    end
                end

                ST_WAIT_HI: begin
                    if (tx_done)
                        main_state <= ST_SEND_LO;
                end

                // Send low byte of pixel[pixel_idx]
                ST_SEND_LO: begin
                    if (!tx_busy) begin
                        tx_data  <= pixel_latch[pixel_idx][7:0];
                        tx_start <= 1'b1;
                        main_state <= ST_WAIT_LO;
                    end
                end

                ST_WAIT_LO: begin
                    if (tx_done) begin
                        if (pixel_idx == IMG_PIXELS - 1) begin
                            main_state <= ST_SEND_FOOTER;
                        end else begin
                            pixel_idx  <= pixel_idx + 7'd1;
                            main_state <= ST_SEND_HI;
                        end
                    end
                end

                // Send footer byte (0x55 = end of frame)
                ST_SEND_FOOTER: begin
                    if (!tx_busy) begin
                        tx_data  <= 8'h55;
                        tx_start <= 1'b1;
                        main_state <= ST_WAIT_FTR;
                    end
                end

                ST_WAIT_FTR: begin
                    if (tx_done)
                        main_state <= ST_DONE;
                end

                ST_DONE: begin
                    led[15:12] <= 4'b1000;  // Status: done
                    main_state <= ST_IDLE;
                end

                default: main_state <= ST_IDLE;
            endcase
        end
    end

endmodule
