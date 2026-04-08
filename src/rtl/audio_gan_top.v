//==============================================================================
// Audio Synthesizer GAN - Top Module
// Real-Time Neural Audio Synthesis on FPGA
// Target: Basys 3 (Artix-7 XC7A35T-1CPG236C)
// 29th LSI Design Contest - Level 4 (Advanced)
//
// System Architecture:
//   Latent Vector (SW) -> GAN Generator -> Sample Buffer -> PWM DAC -> Audio Out
//                                       -> UART TX -> PC Visualizer
//
// The GAN generator synthesizes one period of an analog-style waveform
// (64 samples) from a 4-dimensional latent vector. The waveform is then
// looped at a selectable fundamental frequency (125 Hz - 1 kHz) and
// output through a PWM DAC on PMOD JA.
//
// 8 pre-trained timbres: sine, sawtooth, square, triangle,
//                        kick drum, snare, bass, pluck
//
// I/O Mapping:
//   SW[3:0]    -> latent vector (16 timbral variations per sound)
//   SW[6:4]    -> timbre select (8 pre-trained waveforms)
//   SW[15:14]  -> pitch (125 / 250 / 500 / 1000 Hz fundamental)
//   BTNC       -> reset (active-high)
//   BTNU       -> manual generate trigger
//   JA[0]      -> PWM audio output (requires external RC low-pass filter)
//   LED[15:0]  -> status FSM + waveform amplitude VU meter
//   UART TX    -> 64 sample values to PC (115200 baud, 8N1)
//==============================================================================

module audio_gan_top (
    input  wire        clk,           // 100 MHz system clock (W5)
    input  wire        rst,           // Active-high reset, center button (U18)
    input  wire [3:0]  z_in,          // Latent vector select (SW0-SW3)
    input  wire [2:0]  sound_sel,     // Timbre select (SW4-SW6)
    input  wire [1:0]  pitch_sel,     // Playback rate (SW14-SW15)
    input  wire        btn_gen,       // Generate button (BTNU - T18)
    output wire        uart_tx,       // UART transmit (A18)
    output wire        pwm_out,       // PWM audio output (JA[0] - J1)
    output reg  [15:0] led            // Status LEDs
);

    //--------------------------------------------------------------------------
    // Parameters
    //--------------------------------------------------------------------------
    parameter DATA_WIDTH = 16;
    parameter FRAC_BITS  = 8;
    parameter G_INPUT    = 4;
    parameter N_SAMPLES  = 64;

    //--------------------------------------------------------------------------
    // Reset / signal conditioning
    //--------------------------------------------------------------------------
    wire rst_n = ~rst;

    // Button synchronizer + edge detector (2-stage metastability guard)
    reg [2:0] btn_sync;
    wire btn_pulse = btn_sync[1] & ~btn_sync[2];

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            btn_sync <= 3'b000;
        else
            btn_sync <= {btn_sync[1:0], btn_gen};
    end

    // Switch change detector (auto-regenerate on any parameter change)
    reg [3:0] z_in_prev;
    reg [2:0] sound_sel_prev;
    reg       sw_changed;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            z_in_prev      <= 4'b0000;
            sound_sel_prev <= 3'b000;
            sw_changed     <= 1'b0;
        end else begin
            z_in_prev      <= z_in;
            sound_sel_prev <= sound_sel;
            sw_changed     <= (z_in != z_in_prev) || (sound_sel != sound_sel_prev);
        end
    end

    //--------------------------------------------------------------------------
    // Map switches to Q8.8 latent values
    // Each switch maps to +0.5 (ON) or -0.5 (OFF) in Q8.8
    //--------------------------------------------------------------------------
    wire [G_INPUT*DATA_WIDTH-1:0] z_vec;
    assign z_vec[0*DATA_WIDTH +: DATA_WIDTH] = z_in[0] ? 16'sd128 : -16'sd128;
    assign z_vec[1*DATA_WIDTH +: DATA_WIDTH] = z_in[1] ? 16'sd128 : -16'sd128;
    assign z_vec[2*DATA_WIDTH +: DATA_WIDTH] = z_in[2] ? 16'sd128 : -16'sd128;
    assign z_vec[3*DATA_WIDTH +: DATA_WIDTH] = z_in[3] ? 16'sd128 : -16'sd128;

    //--------------------------------------------------------------------------
    // GAN Audio Waveform Generator
    //--------------------------------------------------------------------------
    wire [N_SAMPLES*DATA_WIDTH-1:0] gen_samples;
    wire gen_done;
    reg  gen_start;

    audio_waveform_generator #(
        .DATA_WIDTH  (DATA_WIDTH),
        .FRAC_BITS   (FRAC_BITS),
        .G_INPUT     (G_INPUT),
        .G_HIDDEN    (16),
        .N_SAMPLES   (N_SAMPLES),
        .N_TIMBRES   (8),
        .MEM_FILE_W2 ("audio_w_g2.mem"),
        .MEM_FILE_B2 ("audio_b_g2.mem"),
        .MEM_FILE_W3 ("audio_w_g3.mem"),
        .MEM_FILE_B3 ("audio_b_g3.mem")
    ) u_gen (
        .clk        (clk),
        .rst_n      (rst_n),
        .start      (gen_start),
        .timbre_sel (sound_sel),
        .z_in       (z_vec),
        .samples    (gen_samples),
        .done       (gen_done)
    );

    //--------------------------------------------------------------------------
    // Sample latch + PWM conversion
    //--------------------------------------------------------------------------
    reg signed [DATA_WIDTH-1:0] sample_buf [0:N_SAMPLES-1];
    reg [7:0] pwm_sample;        // Current 8-bit unsigned sample for PWM
    reg [5:0] play_idx;          // Current playback position (0-63)
    reg       playback_active;   // Audio playback enabled

    // Playback rate counter (controls sample rate -> fundamental frequency)
    // fundamental_freq = clk_freq / (N_SAMPLES * rate_limit)
    // pitch_sel: 0=~125Hz, 1=~250Hz, 2=~500Hz, 3=~1kHz
    reg [15:0] rate_counter;
    reg [15:0] rate_limit;

    always @(*) begin
        case (pitch_sel)
            2'b00: rate_limit = 16'd12500;   // 100M/(64*125) = 12500 -> 125 Hz
            2'b01: rate_limit = 16'd6250;    // 100M/(64*250) = 6250  -> 250 Hz
            2'b10: rate_limit = 16'd3125;    // 100M/(64*500) = 3125  -> 500 Hz
            2'b11: rate_limit = 16'd1562;    // 100M/(64*1k)  = 1562  -> 1 kHz
        endcase
    end

    // Convert Q8.8 signed [0, 1.0] to 8-bit unsigned [0, 255] for PWM
    wire [7:0] sample_unsigned = sample_buf[play_idx][15] ? 8'd0 :
                                 (sample_buf[play_idx][FRAC_BITS-1:0] > 8'hFF) ? 8'hFF :
                                 sample_buf[play_idx][FRAC_BITS-1:0];

    // Playback controller - loops waveform at selected pitch
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            play_idx       <= 6'd0;
            rate_counter   <= 16'd0;
            pwm_sample     <= 8'd128;
            playback_active <= 1'b0;
        end else if (playback_active) begin
            pwm_sample <= sample_unsigned;
            if (rate_counter >= rate_limit) begin
                rate_counter <= 16'd0;
                play_idx     <= play_idx + 6'd1; // wraps at 64
            end else begin
                rate_counter <= rate_counter + 16'd1;
            end
        end else begin
            pwm_sample <= 8'd128; // silence (mid-level)
        end
    end

    // PWM DAC (8-bit, 390 kHz carrier at 100 MHz clock)
    pwm_dac u_pwm (
        .clk     (clk),
        .rst_n   (rst_n),
        .sample  (pwm_sample),
        .pwm_out (pwm_out)
    );

    //--------------------------------------------------------------------------
    // UART Transmitter - sends waveform data to PC for visualization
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

    reg tx_busy_prev;
    wire tx_done = tx_busy_prev & ~tx_busy;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            tx_busy_prev <= 1'b0;
        else
            tx_busy_prev <= tx_busy;
    end

    //--------------------------------------------------------------------------
    // Main Control FSM
    // Flow: IDLE -> GENERATE -> WAIT -> UART_SEND -> PLAYBACK
    //--------------------------------------------------------------------------
    localparam [3:0] ST_IDLE        = 4'd0,
                     ST_GENERATE    = 4'd1,
                     ST_WAIT_GEN    = 4'd2,
                     ST_SEND_HEADER = 4'd3,
                     ST_WAIT_HDR    = 4'd4,
                     ST_SEND_HI     = 4'd5,
                     ST_WAIT_HI     = 4'd6,
                     ST_SEND_LO     = 4'd7,
                     ST_WAIT_LO     = 4'd8,
                     ST_SEND_FOOTER = 4'd9,
                     ST_WAIT_FTR    = 4'd10,
                     ST_DONE        = 4'd11;

    reg [3:0] main_state;
    reg [5:0] sample_idx;
    reg       init_done;

    integer k;
    initial k = 0;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            main_state     <= ST_IDLE;
            gen_start      <= 1'b0;
            tx_start       <= 1'b0;
            tx_data        <= 8'd0;
            sample_idx     <= 6'd0;
            init_done      <= 1'b0;
            playback_active <= 1'b0;
            led            <= 16'd0;
            for (k = 0; k < N_SAMPLES; k = k + 1)
                sample_buf[k] <= 16'd0;
        end else begin
            gen_start <= 1'b0;
            tx_start  <= 1'b0;

            case (main_state)
                ST_IDLE: begin
                    led[15:12] <= 4'b0001;
                    led[11:9]  <= sound_sel;

                    if (btn_pulse || sw_changed || !init_done) begin
                        main_state <= ST_GENERATE;
                        init_done  <= 1'b1;
                        playback_active <= 1'b0;  // pause during generation
                    end
                end

                ST_GENERATE: begin
                    led[15:12] <= 4'b0010;
                    gen_start  <= 1'b1;
                    main_state <= ST_WAIT_GEN;
                end

                ST_WAIT_GEN: begin
                    if (gen_done) begin
                        for (k = 0; k < N_SAMPLES; k = k + 1)
                            sample_buf[k] <= gen_samples[k*DATA_WIDTH +: DATA_WIDTH];

                        // LED VU meter: show amplitude of 8 evenly-spaced samples
                        led[7:0] <= {
                            (gen_samples[56*DATA_WIDTH +: DATA_WIDTH] > 16'h0080),
                            (gen_samples[48*DATA_WIDTH +: DATA_WIDTH] > 16'h0080),
                            (gen_samples[40*DATA_WIDTH +: DATA_WIDTH] > 16'h0080),
                            (gen_samples[32*DATA_WIDTH +: DATA_WIDTH] > 16'h0080),
                            (gen_samples[24*DATA_WIDTH +: DATA_WIDTH] > 16'h0080),
                            (gen_samples[16*DATA_WIDTH +: DATA_WIDTH] > 16'h0080),
                            (gen_samples[8*DATA_WIDTH  +: DATA_WIDTH] > 16'h0080),
                            (gen_samples[0*DATA_WIDTH  +: DATA_WIDTH] > 16'h0080)
                        };

                        playback_active <= 1'b1;  // start audio playback
                        main_state      <= ST_SEND_HEADER;
                        sample_idx      <= 6'd0;
                    end
                end

                // UART protocol: 0xAA [HI LO]*64 0x55
                ST_SEND_HEADER: begin
                    led[15:12] <= 4'b0100;
                    if (!tx_busy) begin
                        tx_data    <= 8'hAA;
                        tx_start   <= 1'b1;
                        main_state <= ST_WAIT_HDR;
                    end
                end

                ST_WAIT_HDR: begin
                    if (tx_done) main_state <= ST_SEND_HI;
                end

                ST_SEND_HI: begin
                    if (!tx_busy) begin
                        tx_data    <= sample_buf[sample_idx][15:8];
                        tx_start   <= 1'b1;
                        main_state <= ST_WAIT_HI;
                    end
                end

                ST_WAIT_HI: begin
                    if (tx_done) main_state <= ST_SEND_LO;
                end

                ST_SEND_LO: begin
                    if (!tx_busy) begin
                        tx_data    <= sample_buf[sample_idx][7:0];
                        tx_start   <= 1'b1;
                        main_state <= ST_WAIT_LO;
                    end
                end

                ST_WAIT_LO: begin
                    if (tx_done) begin
                        if (sample_idx == N_SAMPLES - 1)
                            main_state <= ST_SEND_FOOTER;
                        else begin
                            sample_idx <= sample_idx + 6'd1;
                            main_state <= ST_SEND_HI;
                        end
                    end
                end

                ST_SEND_FOOTER: begin
                    if (!tx_busy) begin
                        tx_data    <= 8'h55;
                        tx_start   <= 1'b1;
                        main_state <= ST_WAIT_FTR;
                    end
                end

                ST_WAIT_FTR: begin
                    if (tx_done) main_state <= ST_DONE;
                end

                ST_DONE: begin
                    led[15:12] <= 4'b1000;
                    main_state <= ST_IDLE;
                end

                default: main_state <= ST_IDLE;
            endcase
        end
    end

endmodule
