//==============================================================================
// Sprite Discriminator Module - Parameterized, Array-Based
// Architecture: IMG_PIXELS -> D_HIDDEN (ReLU) -> 1 (Sigmoid)
// Default:      64 -> 16 -> 1
// Target: Basys 3 (Artix-7) - 29th LSI Design Contest
//==============================================================================

module sprite_discriminator #(
    parameter DATA_WIDTH  = 16,
    parameter FRAC_BITS   = 8,
    parameter IMG_PIXELS  = 64,
    parameter D_HIDDEN    = 16,
    parameter MEM_FILE_W2 = "sprite_w_d2.mem",
    parameter MEM_FILE_B2 = "sprite_b_d2.mem",
    parameter MEM_FILE_W3 = "sprite_w_d3.mem",
    parameter MEM_FILE_B3 = "sprite_b_d3.mem"
)(
    input  wire                    clk,
    input  wire                    rst_n,
    input  wire                    start,

    // Input image (flattened 8x8, Q8.8)
    input  wire signed [DATA_WIDTH-1:0] x_in [0:IMG_PIXELS-1],

    // Output probability (Q8.8)
    output reg  signed [DATA_WIDTH-1:0] y,
    output reg                          done
);

    //--------------------------------------------------------------------------
    // Weight storage (loaded from .mem files)
    //--------------------------------------------------------------------------
    reg signed [DATA_WIDTH-1:0] W_d2 [0:D_HIDDEN*IMG_PIXELS-1];
    reg signed [DATA_WIDTH-1:0] b_d2 [0:D_HIDDEN-1];
    reg signed [DATA_WIDTH-1:0] W_d3 [0:D_HIDDEN-1];
    reg signed [DATA_WIDTH-1:0] b_d3 [0:0];  // Single-element array for $readmemh

    initial begin
        $readmemh(MEM_FILE_W2, W_d2);
        $readmemh(MEM_FILE_B2, b_d2);
        $readmemh(MEM_FILE_W3, W_d3);
        $readmemh(MEM_FILE_B3, b_d3);
    end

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

    //--------------------------------------------------------------------------
    // Computation registers
    //--------------------------------------------------------------------------
    reg signed [31:0] acc;
    reg signed [DATA_WIDTH-1:0] hidden [0:D_HIDDEN-1];

    // Sigmoid LUT
    reg  signed [DATA_WIDTH-1:0] sigmoid_in;
    wire signed [DATA_WIDTH-1:0] sigmoid_out;

    sigmoid_lut u_sigmoid (
        .x(sigmoid_in),
        .y(sigmoid_out)
    );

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
            acc        <= 32'd0;
            y          <= {DATA_WIDTH{1'b0}};
            sigmoid_in <= {DATA_WIDTH{1'b0}};
            for (i = 0; i < D_HIDDEN; i = i + 1)
                hidden[i] <= {DATA_WIDTH{1'b0}};
        end else begin
            case (state)
                IDLE: begin
                    done <= 1'b0;
                    if (start) begin
                        state      <= LAYER2_INIT;
                        neuron_idx <= 7'd0;
                    end
                end

                //--------------------------------------------------------------
                // LAYER 2: Hidden (IMG_PIXELS -> D_HIDDEN, ReLU)
                //--------------------------------------------------------------
                LAYER2_INIT: begin
                    acc <= {{16{b_d2[neuron_idx][DATA_WIDTH-1]}}, b_d2[neuron_idx]} <<< FRAC_BITS;
                    input_idx <= 7'd0;
                    state <= LAYER2_MAC;
                end

                LAYER2_MAC: begin
                    acc <= acc + W_d2[neuron_idx * IMG_PIXELS + input_idx] * x_in[input_idx];

                    if (input_idx == IMG_PIXELS - 1) begin
                        state <= LAYER2_ACTIVATE;
                    end else begin
                        input_idx <= input_idx + 7'd1;
                    end
                end

                LAYER2_ACTIVATE: begin
                    // ReLU
                    if (acc[31] == 1'b0)
                        hidden[neuron_idx] <= acc[FRAC_BITS +: DATA_WIDTH];
                    else
                        hidden[neuron_idx] <= {DATA_WIDTH{1'b0}};

                    if (neuron_idx == D_HIDDEN - 1) begin
                        state      <= LAYER3_INIT;
                        neuron_idx <= 7'd0;
                    end else begin
                        neuron_idx <= neuron_idx + 7'd1;
                        state      <= LAYER2_INIT;
                    end
                end

                //--------------------------------------------------------------
                // LAYER 3: Output (D_HIDDEN -> 1, Sigmoid)
                //--------------------------------------------------------------
                LAYER3_INIT: begin
                    acc <= {{16{b_d3[0][DATA_WIDTH-1]}}, b_d3[0]} <<< FRAC_BITS;
                    input_idx <= 7'd0;
                    state <= LAYER3_MAC;
                end

                LAYER3_MAC: begin
                    acc <= acc + W_d3[input_idx] * hidden[input_idx];

                    if (input_idx == D_HIDDEN - 1) begin
                        state <= LAYER3_ACTIVATE;
                    end else begin
                        input_idx <= input_idx + 7'd1;
                    end
                end

                LAYER3_ACTIVATE: begin
                    sigmoid_in <= acc[FRAC_BITS +: DATA_WIDTH];
                    state <= OUTPUT_DONE;
                end

                OUTPUT_DONE: begin
                    y    <= sigmoid_out;
                    done <= 1'b1;
                    state <= IDLE;
                end

                default: state <= IDLE;
            endcase
        end
    end

endmodule
