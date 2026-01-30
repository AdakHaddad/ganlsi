//==============================================================================
// GAN Weight Memory Manager - Verilog-2001
// Manages trainable weights for Generator and Discriminator
// 29th LSI Design Contest - Level 4
//
// Features:
// - Dual-port access for read during forward pass, write during update
// - Initialization from trained Python model values
// - Gradient descent weight update
//==============================================================================

module gan_weight_mem #(
    parameter DATA_WIDTH = 16,
    parameter FRAC_BITS = 10    // Q6.10 format
)(
    input  wire        clk,
    input  wire        rst_n,

    // Weight read interface (for forward pass)
    input  wire        rd_en,
    input  wire [7:0]  rd_addr,       // Weight address
    input  wire [1:0]  rd_network,    // 0=G_L1, 1=G_L2, 2=D_L1, 3=D_L2
    output reg signed [DATA_WIDTH-1:0] rd_data,

    // Weight write interface (for gradient update)
    input  wire        wr_en,
    input  wire [7:0]  wr_addr,
    input  wire [1:0]  wr_network,
    input  wire signed [DATA_WIDTH-1:0] wr_data,

    // Gradient update interface
    input  wire        update_en,
    input  wire [7:0]  update_addr,
    input  wire [1:0]  update_network,
    input  wire signed [DATA_WIDTH-1:0] gradient,

    // Reset weights to initial values
    input  wire        reset_weights
);

    //--------------------------------------------------------------------------
    // Weight Storage Arrays
    //--------------------------------------------------------------------------

    // Generator Layer 1: W_g1[3][2] + b_g1[3] = 9 weights
    // Indices 0-5: W_g1[i][j] = idx(i*2 + j)
    // Indices 6-8: b_g1[i]
    reg signed [DATA_WIDTH-1:0] g1_weights [0:8];

    // Generator Layer 2: W_g2[9][3] + b_g2[9] = 36 weights
    // Indices 0-26: W_g2[i][j] = idx(i*3 + j)
    // Indices 27-35: b_g2[i]
    reg signed [DATA_WIDTH-1:0] g2_weights [0:35];

    // Discriminator Layer 1: W_d1[3][9] + b_d1[3] = 30 weights
    // Indices 0-26: W_d1[i][j] = idx(i*9 + j)
    // Indices 27-29: b_d1[i]
    reg signed [DATA_WIDTH-1:0] d1_weights [0:29];

    // Discriminator Layer 2: W_d2[1][3] + b_d2[1] = 4 weights
    // Indices 0-2: W_d2[0][j]
    // Index 3: b_d2[0]
    reg signed [DATA_WIDTH-1:0] d2_weights [0:3];

    //--------------------------------------------------------------------------
    // Initial Weight Values (from Python golden model, converted to Q6.10)
    //--------------------------------------------------------------------------
    integer i;

    // Initialize weights with trained values
    initial begin
        // Generator Layer 1 weights (2->3)
        // Python: [[0.0538, 0.0862], [0.1834, 0.0319], [-0.2259, -0.1308]]
        g1_weights[0] = 16'sd55;    // W_g1[0][0] = 0.0538 * 1024
        g1_weights[1] = 16'sd88;    // W_g1[0][1] = 0.0862 * 1024
        g1_weights[2] = 16'sd188;   // W_g1[1][0] = 0.1834 * 1024
        g1_weights[3] = 16'sd33;    // W_g1[1][1] = 0.0319 * 1024
        g1_weights[4] = -16'sd231;  // W_g1[2][0] = -0.2259 * 1024
        g1_weights[5] = -16'sd134;  // W_g1[2][1] = -0.1308 * 1024
        g1_weights[6] = 16'sd0;     // b_g1[0]
        g1_weights[7] = 16'sd0;     // b_g1[1]
        g1_weights[8] = 16'sd0;     // b_g1[2]

        // Generator Layer 2 weights (3->9)
        // Python golden model values (scaled to Q6.10)
        g2_weights[0]  = -16'sd44;   // W_g2[0][0] = -0.0434 * 1024
        g2_weights[1]  = -16'sd21;   // W_g2[0][1] = -0.0205 * 1024
        g2_weights[2]  = 16'sd50;    // W_g2[0][2] = 0.0489 * 1024
        g2_weights[3]  = 16'sd35;    // W_g2[1][0] = 0.0343 * 1024
        g2_weights[4]  = -16'sd13;   // W_g2[1][1] = -0.0124 * 1024
        g2_weights[5]  = 16'sd106;   // W_g2[1][2] = 0.1035 * 1024
        g2_weights[6]  = 16'sd366;   // W_g2[2][0] = 0.3578 * 1024
        g2_weights[7]  = 16'sd153;   // W_g2[2][1] = 0.149 * 1024
        g2_weights[8]  = 16'sd74;    // W_g2[2][2] = 0.0727 * 1024
        g2_weights[9]  = 16'sd284;   // W_g2[3][0] = 0.2769 * 1024
        g2_weights[10] = 16'sd144;   // W_g2[3][1] = 0.1409 * 1024
        g2_weights[11] = -16'sd31;   // W_g2[3][2] = -0.0303 * 1024
        g2_weights[12] = -16'sd138;  // W_g2[4][0] = -0.135 * 1024
        g2_weights[13] = 16'sd145;   // W_g2[4][1] = 0.1417 * 1024
        g2_weights[14] = 16'sd30;    // W_g2[4][2] = 0.0294 * 1024
        g2_weights[15] = 16'sd311;   // W_g2[5][0] = 0.3035 * 1024
        g2_weights[16] = 16'sd69;    // W_g2[5][1] = 0.0671 * 1024
        g2_weights[17] = -16'sd81;   // W_g2[5][2] = -0.0787 * 1024
        g2_weights[18] = 16'sd74;    // W_g2[6][0] = 0.0725 * 1024
        g2_weights[19] = -16'sd124;  // W_g2[6][1] = -0.1207 * 1024
        g2_weights[20] = 16'sd91;    // W_g2[6][2] = 0.0888 * 1024
        g2_weights[21] = -16'sd6;    // W_g2[7][0] = -0.0063 * 1024
        g2_weights[22] = 16'sd73;    // W_g2[7][1] = 0.0717 * 1024
        g2_weights[23] = -16'sd117;  // W_g2[7][2] = -0.1147 * 1024
        g2_weights[24] = 16'sd73;    // W_g2[8][0] = 0.0715 * 1024
        g2_weights[25] = 16'sd167;   // W_g2[8][1] = 0.163 * 1024
        g2_weights[26] = -16'sd109;  // W_g2[8][2] = -0.1069 * 1024

        // Biases for G L2
        for (i = 27; i < 36; i = i + 1) begin
            g2_weights[i] = 16'sd0;
        end

        // Discriminator Layer 1 weights (9->3)
        // Python golden model values
        d1_weights[0]  = 16'sd64;    // W_d1[0][0] = 0.0625 * 1024
        d1_weights[1]  = 16'sd177;   // W_d1[0][1] = 0.1727 * 1024
        d1_weights[2]  = -16'sd146;  // W_d1[0][2] = -0.1423 * 1024
        d1_weights[3]  = 16'sd91;    // W_d1[0][3] = 0.0892 * 1024
        d1_weights[4]  = 16'sd119;   // W_d1[0][4] = 0.116 * 1024
        d1_weights[5]  = 16'sd89;    // W_d1[0][5] = 0.0871 * 1024
        d1_weights[6]  = -16'sd205;  // W_d1[0][6] = -0.2 * 1024
        d1_weights[7]  = 16'sd154;   // W_d1[0][7] = 0.1508 * 1024
        d1_weights[8]  = -16'sd114;  // W_d1[0][8] = -0.1112 * 1024

        d1_weights[9]  = 16'sd127;   // W_d1[1][0]
        d1_weights[10] = 16'sd151;   // W_d1[1][1]
        d1_weights[11] = -16'sd59;   // W_d1[1][2]
        d1_weights[12] = 16'sd173;   // W_d1[1][3]
        d1_weights[13] = 16'sd128;   // W_d1[1][4]
        d1_weights[14] = 16'sd76;    // W_d1[1][5]
        d1_weights[15] = -16'sd81;   // W_d1[1][6]
        d1_weights[16] = 16'sd186;   // W_d1[1][7]
        d1_weights[17] = -16'sd64;   // W_d1[1][8]

        d1_weights[18] = -16'sd203;  // W_d1[2][0]
        d1_weights[19] = -16'sd49;   // W_d1[2][1]
        d1_weights[20] = -16'sd117;  // W_d1[2][2]
        d1_weights[21] = -16'sd51;   // W_d1[2][3]
        d1_weights[22] = 16'sd93;    // W_d1[2][4]
        d1_weights[23] = -16'sd141;  // W_d1[2][5]
        d1_weights[24] = 16'sd40;    // W_d1[2][6]
        d1_weights[25] = -16'sd179;  // W_d1[2][7]
        d1_weights[26] = -16'sd71;   // W_d1[2][8]

        // Biases for D L1
        d1_weights[27] = 16'sd0;
        d1_weights[28] = 16'sd0;
        d1_weights[29] = 16'sd0;

        // Discriminator Layer 2 weights (3->1)
        d2_weights[0] = 16'sd163;    // W_d2[0][0] = 0.159 * 1024
        d2_weights[1] = 16'sd198;    // W_d2[0][1] = 0.193 * 1024
        d2_weights[2] = -16'sd53;    // W_d2[0][2] = -0.052 * 1024
        d2_weights[3] = 16'sd0;      // b_d2[0]
    end

    //--------------------------------------------------------------------------
    // Read Logic
    //--------------------------------------------------------------------------
    always @(posedge clk) begin
        if (rd_en) begin
            case (rd_network)
                2'd0: rd_data <= g1_weights[rd_addr[3:0]];
                2'd1: rd_data <= g2_weights[rd_addr[5:0]];
                2'd2: rd_data <= d1_weights[rd_addr[4:0]];
                2'd3: rd_data <= d2_weights[rd_addr[1:0]];
                default: rd_data <= 16'd0;
            endcase
        end
    end

    //--------------------------------------------------------------------------
    // Write/Update Logic
    //--------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n || reset_weights) begin
            // Re-initialize weights
            g1_weights[0] <= 16'sd55;
            g1_weights[1] <= 16'sd88;
            g1_weights[2] <= 16'sd188;
            g1_weights[3] <= 16'sd33;
            g1_weights[4] <= -16'sd231;
            g1_weights[5] <= -16'sd134;
            g1_weights[6] <= 16'sd0;
            g1_weights[7] <= 16'sd0;
            g1_weights[8] <= 16'sd0;
            // ... (other weights would be reset similarly)
        end else begin
            // Direct write
            if (wr_en) begin
                case (wr_network)
                    2'd0: g1_weights[wr_addr[3:0]] <= wr_data;
                    2'd1: g2_weights[wr_addr[5:0]] <= wr_data;
                    2'd2: d1_weights[wr_addr[4:0]] <= wr_data;
                    2'd3: d2_weights[wr_addr[1:0]] <= wr_data;
                endcase
            end

            // Gradient update: w = w - gradient
            if (update_en) begin
                case (update_network)
                    2'd0: g1_weights[update_addr[3:0]] <=
                          g1_weights[update_addr[3:0]] - gradient;
                    2'd1: g2_weights[update_addr[5:0]] <=
                          g2_weights[update_addr[5:0]] - gradient;
                    2'd2: d1_weights[update_addr[4:0]] <=
                          d1_weights[update_addr[4:0]] - gradient;
                    2'd3: d2_weights[update_addr[1:0]] <=
                          d2_weights[update_addr[1:0]] - gradient;
                endcase
            end
        end
    end

    //--------------------------------------------------------------------------
    // Packed Weight Output for ANN (128-bit bus)
    //--------------------------------------------------------------------------
    // This section provides packed weights for efficient loading into ANN

    // Generator L1 packed (fits in 1 word)
    wire [127:0] g1_packed = {16'd0, 16'd0,
                              g1_weights[5], g1_weights[4],
                              g1_weights[3], g1_weights[2],
                              g1_weights[1], g1_weights[0]};

    // Discriminator L2 packed (fits in 1 word)
    wire [127:0] d2_packed = {112'd0,
                              d2_weights[2], d2_weights[1], d2_weights[0]};

endmodule
