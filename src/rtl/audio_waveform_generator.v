//==============================================================================
// Audio Waveform Generator - GAN-Based Neural Audio Synthesis Engine
// Architecture: G_INPUT -> G_HIDDEN (ReLU) -> N_SAMPLES (Sigmoid)
// Default:      4 -> 16 -> 64 (64 samples per waveform period)
//
// Target: Basys 3 (Artix-7 XC7A35T) - 29th LSI Design Contest
// All ports use flat packed buses for Verilog-2001 compatibility.
//==============================================================================

module audio_waveform_generator #(
    parameter DATA_WIDTH  = 16,
    parameter FRAC_BITS   = 8,
    parameter G_INPUT     = 4,
    parameter G_HIDDEN    = 16,
    parameter N_SAMPLES   = 64,
    parameter N_TIMBRES   = 8,
    parameter MEM_FILE_W2 = "audio_w_g2.mem",
    parameter MEM_FILE_B2 = "audio_b_g2.mem",
    parameter MEM_FILE_W3 = "audio_w_g3.mem",
    parameter MEM_FILE_B3 = "audio_b_g3.mem"
)(
    input  wire                              clk,
    input  wire                              rst_n,
    input  wire                              start,
    input  wire [2:0]                        timbre_sel,
    input  wire [G_INPUT*DATA_WIDTH-1:0]     z_in,       // flat packed latent vector
    output reg  [N_SAMPLES*DATA_WIDTH-1:0]   samples,    // flat packed output samples
    output reg                               done
);

    //--------------------------------------------------------------------------
    // Weight storage (multi-timbre bank, loaded from .mem files)
    //--------------------------------------------------------------------------
    (* rom_style = "block" *) reg signed [DATA_WIDTH-1:0] W_g2 [0:N_TIMBRES*G_HIDDEN*G_INPUT-1];
    (* rom_style = "block" *) reg signed [DATA_WIDTH-1:0] b_g2 [0:N_TIMBRES*G_HIDDEN-1];
    (* rom_style = "block" *) reg signed [DATA_WIDTH-1:0] W_g3 [0:N_TIMBRES*N_SAMPLES*G_HIDDEN-1];
    (* rom_style = "block" *) reg signed [DATA_WIDTH-1:0] b_g3 [0:N_TIMBRES*N_SAMPLES-1];

    initial begin
        $readmemh(MEM_FILE_W2, W_g2);
        $readmemh(MEM_FILE_B2, b_g2);
        $readmemh(MEM_FILE_W3, W_g3);
        $readmemh(MEM_FILE_B3, b_g3);
    end

    //--------------------------------------------------------------------------
    // Timbre selection latch and weight bank offsets
    //--------------------------------------------------------------------------
    reg [2:0] timbre_sel_r;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            timbre_sel_r <= 3'd0;
        else if (start)
            timbre_sel_r <= timbre_sel;
    end

    wire [12:0] w2_offset = timbre_sel_r * (G_HIDDEN * G_INPUT);
    wire [6:0]  b2_offset = timbre_sel_r * G_HIDDEN;
    wire [12:0] w3_offset = timbre_sel_r * (N_SAMPLES * G_HIDDEN);
    wire [8:0]  b3_offset = timbre_sel_r * N_SAMPLES;

    //--------------------------------------------------------------------------
    // State Machine
    //--------------------------------------------------------------------------
    localparam [2:0] IDLE            = 3'd0,
                     LAYER2_INIT     = 3'd1,
                     LAYER2_MAC      = 3'd2,
                     LAYER2_ACTIVATE = 3'd3,
                     LAYER3_INIT     = 3'd4,
                     LAYER3_MAC      = 3'd5,
                     LAYER3_ACTIVATE = 3'd6,
                     OUTPUT_DONE     = 3'd7;

    reg [2:0]  state;
    reg [6:0]  neuron_idx;
    reg [6:0]  input_idx;
    reg [6:0]  sigmoid_cnt;

    //--------------------------------------------------------------------------
    // Computation registers
    //--------------------------------------------------------------------------
    reg signed [31:0] acc;
    reg signed [DATA_WIDTH-1:0] hidden [0:G_HIDDEN-1];

    // Sigmoid LUT (shared, time-multiplexed)
    reg  signed [DATA_WIDTH-1:0] sigmoid_in;
    wire signed [DATA_WIDTH-1:0] sigmoid_out;

    sigmoid_lut u_sigmoid (
        .x(sigmoid_in),
        .y(sigmoid_out)
    );

    // Pre-activation buffer
    reg signed [DATA_WIDTH-1:0] pre_sigmoid [0:N_SAMPLES-1];

    // Extract z_in element from flat bus
    wire signed [DATA_WIDTH-1:0] z_val;
    assign z_val = z_in[input_idx*DATA_WIDTH +: DATA_WIDTH];

    //--------------------------------------------------------------------------
    // Main FSM
    //--------------------------------------------------------------------------
    integer i;
    initial i = 0;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state      <= IDLE;
            done       <= 1'b0;
            neuron_idx <= 7'd0;
            input_idx  <= 7'd0;
            sigmoid_cnt <= 7'd0;
            acc        <= 32'd0;
            sigmoid_in <= {DATA_WIDTH{1'b0}};
            samples    <= {(N_SAMPLES*DATA_WIDTH){1'b0}};
            for (i = 0; i < G_HIDDEN; i = i + 1)
                hidden[i] <= {DATA_WIDTH{1'b0}};
            for (i = 0; i < N_SAMPLES; i = i + 1)
                pre_sigmoid[i] <= {DATA_WIDTH{1'b0}};
        end else begin
            case (state)
                IDLE: begin
                    done <= 1'b0;
                    if (start) begin
                        state      <= LAYER2_INIT;
                        neuron_idx <= 7'd0;
                    end
                end

                // Hidden layer: G_INPUT -> G_HIDDEN, ReLU
                LAYER2_INIT: begin
                    acc <= {{16{b_g2[b2_offset + neuron_idx][DATA_WIDTH-1]}}, b_g2[b2_offset + neuron_idx]} <<< FRAC_BITS;
                    input_idx <= 7'd0;
                    state <= LAYER2_MAC;
                end

                LAYER2_MAC: begin
                    acc <= acc + W_g2[w2_offset + neuron_idx * G_INPUT + input_idx] * z_val;
                    if (input_idx == G_INPUT - 1)
                        state <= LAYER2_ACTIVATE;
                    else
                        input_idx <= input_idx + 7'd1;
                end

                LAYER2_ACTIVATE: begin
                    if (acc[31] == 1'b0)
                        hidden[neuron_idx] <= acc[FRAC_BITS +: DATA_WIDTH];
                    else
                        hidden[neuron_idx] <= {DATA_WIDTH{1'b0}};

                    if (neuron_idx == G_HIDDEN - 1) begin
                        state      <= LAYER3_INIT;
                        neuron_idx <= 7'd0;
                    end else begin
                        neuron_idx <= neuron_idx + 7'd1;
                        state      <= LAYER2_INIT;
                    end
                end

                // Output layer: G_HIDDEN -> N_SAMPLES, Sigmoid
                LAYER3_INIT: begin
                    acc <= {{16{b_g3[b3_offset + neuron_idx][DATA_WIDTH-1]}}, b_g3[b3_offset + neuron_idx]} <<< FRAC_BITS;
                    input_idx <= 7'd0;
                    state <= LAYER3_MAC;
                end

                LAYER3_MAC: begin
                    acc <= acc + W_g3[w3_offset + neuron_idx * G_HIDDEN + input_idx] * hidden[input_idx];
                    if (input_idx == G_HIDDEN - 1)
                        state <= LAYER3_ACTIVATE;
                    else
                        input_idx <= input_idx + 7'd1;
                end

                LAYER3_ACTIVATE: begin
                    pre_sigmoid[neuron_idx] <= acc[FRAC_BITS +: DATA_WIDTH];
                    if (neuron_idx == N_SAMPLES - 1) begin
                        neuron_idx  <= 7'd0;
                        sigmoid_cnt <= 7'd0;
                        sigmoid_in  <= acc[FRAC_BITS +: DATA_WIDTH];
                        state       <= OUTPUT_DONE;
                    end else begin
                        neuron_idx <= neuron_idx + 7'd1;
                        state      <= LAYER3_INIT;
                    end
                end

                // Apply sigmoid via LUT (time-multiplexed)
                OUTPUT_DONE: begin
                    if (sigmoid_cnt == 0) begin
                        sigmoid_in  <= pre_sigmoid[0];
                        sigmoid_cnt <= 7'd1;
                    end else if (sigmoid_cnt <= N_SAMPLES) begin
                        // Write to flat packed output bus
                        samples[(sigmoid_cnt-1)*DATA_WIDTH +: DATA_WIDTH] <= sigmoid_out;

                        if (sigmoid_cnt < N_SAMPLES)
                            sigmoid_in <= pre_sigmoid[sigmoid_cnt];

                        sigmoid_cnt <= sigmoid_cnt + 7'd1;
                    end else begin
                        done  <= 1'b1;
                        state <= IDLE;
                    end
                end

                default: state <= IDLE;
            endcase
        end
    end

endmodule
