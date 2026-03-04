//==============================================================================
// Sprite Generator Module - Parameterized, Array-Based
// Architecture: G_INPUT -> G_HIDDEN (ReLU) -> IMG_PIXELS (Sigmoid)
// Default:      4 -> 16 -> 64 (8x8 sprite)
// Target: Basys 3 (Artix-7) - 29th LSI Design Contest
//==============================================================================

module sprite_generator #(
    parameter DATA_WIDTH  = 16,
    parameter FRAC_BITS   = 8,
    parameter G_INPUT     = 4,
    parameter G_HIDDEN    = 16,
    parameter IMG_PIXELS  = 64,
    parameter N_SPRITES   = 8,
    parameter MEM_FILE_W2 = "sprite_w_g2.mem",
    parameter MEM_FILE_B2 = "sprite_b_g2.mem",
    parameter MEM_FILE_W3 = "sprite_w_g3.mem",
    parameter MEM_FILE_B3 = "sprite_b_g3.mem"
)(
    input  wire                    clk,
    input  wire                    rst_n,
    input  wire                    start,

    // Sprite selection (selects weight bank)
    input  wire [2:0]              sprite_sel,

    // Latent input vector (Q8.8)
    input  wire signed [DATA_WIDTH-1:0] z_in [0:G_INPUT-1],

    // Generated image output (Q8.8)
    output reg  signed [DATA_WIDTH-1:0] pixels [0:IMG_PIXELS-1],
    output reg                          done
);

    //--------------------------------------------------------------------------
    // Weight storage (multi-sprite bank, loaded from .mem files)
    // Each .mem file contains N_SPRITES sets of weights concatenated
    //--------------------------------------------------------------------------
    (* rom_style = "block" *) reg signed [DATA_WIDTH-1:0] W_g2 [0:N_SPRITES*G_HIDDEN*G_INPUT-1];
    (* rom_style = "block" *) reg signed [DATA_WIDTH-1:0] b_g2 [0:N_SPRITES*G_HIDDEN-1];
    (* rom_style = "block" *) reg signed [DATA_WIDTH-1:0] W_g3 [0:N_SPRITES*IMG_PIXELS*G_HIDDEN-1];
    (* rom_style = "block" *) reg signed [DATA_WIDTH-1:0] b_g3 [0:N_SPRITES*IMG_PIXELS-1];

    initial begin
        $readmemh(MEM_FILE_W2, W_g2);
        $readmemh(MEM_FILE_B2, b_g2);
        $readmemh(MEM_FILE_W3, W_g3);
        $readmemh(MEM_FILE_B3, b_g3);
    end

    //--------------------------------------------------------------------------
    // Sprite selection latch and weight bank offsets
    //--------------------------------------------------------------------------
    reg [2:0] sprite_sel_r;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            sprite_sel_r <= 3'd0;
        else if (start)
            sprite_sel_r <= sprite_sel;
    end

    // Base offsets into weight arrays for current sprite
    // G_INPUT=4, G_HIDDEN=16, IMG_PIXELS=64 are all powers of 2 -> shifts
    wire [12:0] w2_offset = sprite_sel_r * (G_HIDDEN * G_INPUT);    // * 64
    wire [6:0]  b2_offset = sprite_sel_r * G_HIDDEN;                // * 16
    wire [12:0] w3_offset = sprite_sel_r * (IMG_PIXELS * G_HIDDEN); // * 1024
    wire [8:0]  b3_offset = sprite_sel_r * IMG_PIXELS;              // * 64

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
    reg [6:0]  neuron_idx;     // Current neuron being computed (max 64)
    reg [6:0]  input_idx;      // Current input index for MAC
    reg [6:0]  sigmoid_cnt;    // Sigmoid activation counter

    //--------------------------------------------------------------------------
    // Computation registers
    //--------------------------------------------------------------------------
    reg signed [31:0] acc;                            // 32-bit accumulator
    reg signed [DATA_WIDTH-1:0] hidden [0:G_HIDDEN-1]; // Hidden layer outputs

    // Sigmoid LUT (shared, time-multiplexed)
    reg  signed [DATA_WIDTH-1:0] sigmoid_in;
    wire signed [DATA_WIDTH-1:0] sigmoid_out;

    sigmoid_lut u_sigmoid (
        .x(sigmoid_in),
        .y(sigmoid_out)
    );

    // Intermediate value for output activation
    reg signed [DATA_WIDTH-1:0] pre_sigmoid [0:IMG_PIXELS-1];

    //--------------------------------------------------------------------------
    // Main FSM
    //--------------------------------------------------------------------------
    integer i;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state      <= IDLE;
            done       <= 1'b0;
            neuron_idx <= 7'd0;
            input_idx  <= 7'd0;
            sigmoid_cnt <= 7'd0;
            acc        <= 32'd0;
            sigmoid_in <= {DATA_WIDTH{1'b0}};
            for (i = 0; i < G_HIDDEN; i = i + 1)
                hidden[i] <= {DATA_WIDTH{1'b0}};
            for (i = 0; i < IMG_PIXELS; i = i + 1) begin
                pixels[i] <= {DATA_WIDTH{1'b0}};
                pre_sigmoid[i] <= {DATA_WIDTH{1'b0}};
            end
        end else begin
            case (state)
                //--------------------------------------------------------------
                // IDLE: wait for start
                //--------------------------------------------------------------
                IDLE: begin
                    done <= 1'b0;
                    if (start) begin
                        state      <= LAYER2_INIT;
                        neuron_idx <= 7'd0;
                    end
                end

                //--------------------------------------------------------------
                // LAYER 2: Hidden layer (G_INPUT -> G_HIDDEN, ReLU)
                //--------------------------------------------------------------
                LAYER2_INIT: begin
                    // Initialize accumulator with bias
                    acc <= {{16{b_g2[b2_offset + neuron_idx][DATA_WIDTH-1]}}, b_g2[b2_offset + neuron_idx]} <<< FRAC_BITS;
                    input_idx <= 7'd0;
                    state <= LAYER2_MAC;
                end

                LAYER2_MAC: begin
                    // MAC: acc += W_g2[neuron][input] * z_in[input]
                    acc <= acc + W_g2[w2_offset + neuron_idx * G_INPUT + input_idx] * z_in[input_idx];

                    if (input_idx == G_INPUT - 1) begin
                        state <= LAYER2_ACTIVATE;
                    end else begin
                        input_idx <= input_idx + 7'd1;
                    end
                end

                LAYER2_ACTIVATE: begin
                    // Extract result and apply ReLU
                    if (acc[31] == 1'b0)
                        hidden[neuron_idx] <= acc[FRAC_BITS +: DATA_WIDTH];
                    else
                        hidden[neuron_idx] <= {DATA_WIDTH{1'b0}};  // ReLU: max(0, x)

                    if (neuron_idx == G_HIDDEN - 1) begin
                        // All hidden neurons computed, move to output layer
                        state      <= LAYER3_INIT;
                        neuron_idx <= 7'd0;
                    end else begin
                        neuron_idx <= neuron_idx + 7'd1;
                        state      <= LAYER2_INIT;
                    end
                end

                //--------------------------------------------------------------
                // LAYER 3: Output layer (G_HIDDEN -> IMG_PIXELS, Sigmoid)
                //--------------------------------------------------------------
                LAYER3_INIT: begin
                    acc <= {{16{b_g3[b3_offset + neuron_idx][DATA_WIDTH-1]}}, b_g3[b3_offset + neuron_idx]} <<< FRAC_BITS;
                    input_idx <= 7'd0;
                    state <= LAYER3_MAC;
                end

                LAYER3_MAC: begin
                    // MAC: acc += W_g3[neuron][input] * hidden[input]
                    acc <= acc + W_g3[w3_offset + neuron_idx * G_HIDDEN + input_idx] * hidden[input_idx];

                    if (input_idx == G_HIDDEN - 1) begin
                        // Store pre-sigmoid value
                        state <= LAYER3_ACTIVATE;
                    end else begin
                        input_idx <= input_idx + 7'd1;
                    end
                end

                LAYER3_ACTIVATE: begin
                    // Store pre-sigmoid value
                    pre_sigmoid[neuron_idx] <= acc[FRAC_BITS +: DATA_WIDTH];

                    if (neuron_idx == IMG_PIXELS - 1) begin
                        // All output neurons computed, apply sigmoid
                        neuron_idx  <= 7'd0;
                        sigmoid_cnt <= 7'd0;
                        sigmoid_in  <= acc[FRAC_BITS +: DATA_WIDTH];
                        state       <= OUTPUT_DONE;
                    end else begin
                        neuron_idx <= neuron_idx + 7'd1;
                        state      <= LAYER3_INIT;
                    end
                end

                //--------------------------------------------------------------
                // OUTPUT: Apply sigmoid via LUT (time-multiplexed)
                //--------------------------------------------------------------
                OUTPUT_DONE: begin
                    // Pipeline: set sigmoid_in, read sigmoid_out next cycle
                    if (sigmoid_cnt == 0) begin
                        // First cycle: set input for pixel 0
                        sigmoid_in  <= pre_sigmoid[0];
                        sigmoid_cnt <= 7'd1;
                    end else if (sigmoid_cnt <= IMG_PIXELS) begin
                        // Capture previous result, set next input
                        pixels[sigmoid_cnt - 1] <= sigmoid_out;

                        if (sigmoid_cnt < IMG_PIXELS) begin
                            sigmoid_in <= pre_sigmoid[sigmoid_cnt];
                        end

                        sigmoid_cnt <= sigmoid_cnt + 7'd1;
                    end else begin
                        // All done
                        done  <= 1'b1;
                        state <= IDLE;
                    end
                end

                default: state <= IDLE;
            endcase
        end
    end

endmodule
