//==============================================================================
// Sigmoid LUT - Approximation using 256-entry lookup table
// Input: Q8.8 fixed-point (-8 to +8 range mapped to 0-255)
// Output: Q8.8 fixed-point (0 to 1 range, i.e., 0 to 256)
//==============================================================================

module sigmoid_lut (
    input  wire signed [15:0] x,      // Q8.8 input
    output reg  signed [15:0] y       // Q8.8 output (0 to 1.0 = 0 to 256)
);

    // LUT index calculation
    wire [7:0] index;
    wire signed [15:0] x_offset;
    reg [15:0] lut_out;

    // Calculate index: shift and offset
    // x ranges from -2048 to +2047 in Q8.8 for [-8, 8]
    assign x_offset = x + 16'sd2048;  // Shift to positive range
    assign index = x_offset[11:4];     // Get 8-bit index

    // Sigmoid LUT values (pre-computed sigmoid(x) * 256 for x = -8 to +8)
    always @(*) begin
        case (index)
            8'd0:   lut_out = 16'd0;
            8'd1:   lut_out = 16'd0;
            8'd2:   lut_out = 16'd0;
            8'd3:   lut_out = 16'd0;
            8'd4:   lut_out = 16'd0;
            8'd5:   lut_out = 16'd0;
            8'd6:   lut_out = 16'd0;
            8'd7:   lut_out = 16'd0;
            8'd8:   lut_out = 16'd0;
            8'd9:   lut_out = 16'd0;
            8'd10:  lut_out = 16'd0;
            8'd11:  lut_out = 16'd0;
            8'd12:  lut_out = 16'd0;
            8'd13:  lut_out = 16'd0;
            8'd14:  lut_out = 16'd0;
            8'd15:  lut_out = 16'd0;
            8'd16:  lut_out = 16'd0;
            8'd17:  lut_out = 16'd0;
            8'd18:  lut_out = 16'd0;
            8'd19:  lut_out = 16'd0;
            8'd20:  lut_out = 16'd0;
            8'd21:  lut_out = 16'd0;
            8'd22:  lut_out = 16'd0;
            8'd23:  lut_out = 16'd0;
            8'd24:  lut_out = 16'd1;
            8'd25:  lut_out = 16'd1;
            8'd26:  lut_out = 16'd1;
            8'd27:  lut_out = 16'd1;
            8'd28:  lut_out = 16'd1;
            8'd29:  lut_out = 16'd1;
            8'd30:  lut_out = 16'd1;
            8'd31:  lut_out = 16'd1;
            8'd32:  lut_out = 16'd1;
            8'd33:  lut_out = 16'd1;
            8'd34:  lut_out = 16'd1;
            8'd35:  lut_out = 16'd1;
            8'd36:  lut_out = 16'd1;
            8'd37:  lut_out = 16'd2;
            8'd38:  lut_out = 16'd2;
            8'd39:  lut_out = 16'd2;
            8'd40:  lut_out = 16'd2;
            8'd41:  lut_out = 16'd2;
            8'd42:  lut_out = 16'd2;
            8'd43:  lut_out = 16'd3;
            8'd44:  lut_out = 16'd3;
            8'd45:  lut_out = 16'd3;
            8'd46:  lut_out = 16'd3;
            8'd47:  lut_out = 16'd4;
            8'd48:  lut_out = 16'd4;
            8'd49:  lut_out = 16'd4;
            8'd50:  lut_out = 16'd5;
            8'd51:  lut_out = 16'd5;
            8'd52:  lut_out = 16'd6;
            8'd53:  lut_out = 16'd6;
            8'd54:  lut_out = 16'd7;
            8'd55:  lut_out = 16'd7;
            8'd56:  lut_out = 16'd8;
            8'd57:  lut_out = 16'd9;
            8'd58:  lut_out = 16'd9;
            8'd59:  lut_out = 16'd10;
            8'd60:  lut_out = 16'd11;
            8'd61:  lut_out = 16'd12;
            8'd62:  lut_out = 16'd13;
            8'd63:  lut_out = 16'd14;
            8'd64:  lut_out = 16'd15;
            8'd65:  lut_out = 16'd16;
            8'd66:  lut_out = 16'd17;
            8'd67:  lut_out = 16'd18;
            8'd68:  lut_out = 16'd20;
            8'd69:  lut_out = 16'd21;
            8'd70:  lut_out = 16'd23;
            8'd71:  lut_out = 16'd25;
            8'd72:  lut_out = 16'd27;
            8'd73:  lut_out = 16'd29;
            8'd74:  lut_out = 16'd31;
            8'd75:  lut_out = 16'd33;
            8'd76:  lut_out = 16'd36;
            8'd77:  lut_out = 16'd39;
            8'd78:  lut_out = 16'd42;
            8'd79:  lut_out = 16'd45;
            8'd80:  lut_out = 16'd48;
            8'd81:  lut_out = 16'd52;
            8'd82:  lut_out = 16'd56;
            8'd83:  lut_out = 16'd60;
            8'd84:  lut_out = 16'd64;
            8'd85:  lut_out = 16'd69;
            8'd86:  lut_out = 16'd74;
            8'd87:  lut_out = 16'd79;
            8'd88:  lut_out = 16'd84;
            8'd89:  lut_out = 16'd90;
            8'd90:  lut_out = 16'd96;
            8'd91:  lut_out = 16'd102;
            8'd92:  lut_out = 16'd109;
            8'd93:  lut_out = 16'd116;
            8'd94:  lut_out = 16'd123;
            8'd95:  lut_out = 16'd131;
            8'd96:  lut_out = 16'd139;
            8'd97:  lut_out = 16'd147;
            8'd98:  lut_out = 16'd155;
            8'd99:  lut_out = 16'd164;
            8'd100: lut_out = 16'd173;
            8'd101: lut_out = 16'd182;
            8'd102: lut_out = 16'd192;
            8'd103: lut_out = 16'd201;
            8'd104: lut_out = 16'd211;
            8'd105: lut_out = 16'd221;
            8'd106: lut_out = 16'd231;
            8'd107: lut_out = 16'd241;
            8'd108: lut_out = 16'd251;
            8'd109: lut_out = 16'd261;
            8'd110: lut_out = 16'd271;
            8'd111: lut_out = 16'd281;
            8'd112: lut_out = 16'd290;
            8'd113: lut_out = 16'd300;
            8'd114: lut_out = 16'd309;
            8'd115: lut_out = 16'd318;
            8'd116: lut_out = 16'd326;
            8'd117: lut_out = 16'd335;
            8'd118: lut_out = 16'd343;
            8'd119: lut_out = 16'd350;
            8'd120: lut_out = 16'd358;
            8'd121: lut_out = 16'd365;
            8'd122: lut_out = 16'd371;
            8'd123: lut_out = 16'd377;
            8'd124: lut_out = 16'd383;
            8'd125: lut_out = 16'd388;
            8'd126: lut_out = 16'd393;
            8'd127: lut_out = 16'd398;
            8'd128: lut_out = 16'd128;  // sigmoid(0) = 0.5
            8'd129: lut_out = 16'd133;
            8'd130: lut_out = 16'd138;
            8'd131: lut_out = 16'd143;
            8'd132: lut_out = 16'd148;
            8'd133: lut_out = 16'd153;
            8'd134: lut_out = 16'd157;
            8'd135: lut_out = 16'd162;
            8'd136: lut_out = 16'd166;
            8'd137: lut_out = 16'd170;
            8'd138: lut_out = 16'd175;
            8'd139: lut_out = 16'd179;
            8'd140: lut_out = 16'd182;
            8'd141: lut_out = 16'd186;
            8'd142: lut_out = 16'd190;
            8'd143: lut_out = 16'd193;
            8'd144: lut_out = 16'd197;
            8'd145: lut_out = 16'd200;
            8'd146: lut_out = 16'd203;
            8'd147: lut_out = 16'd206;
            8'd148: lut_out = 16'd209;
            8'd149: lut_out = 16'd211;
            8'd150: lut_out = 16'd214;
            8'd151: lut_out = 16'd216;
            8'd152: lut_out = 16'd219;
            8'd153: lut_out = 16'd221;
            8'd154: lut_out = 16'd223;
            8'd155: lut_out = 16'd225;
            8'd156: lut_out = 16'd227;
            8'd157: lut_out = 16'd229;
            8'd158: lut_out = 16'd231;
            8'd159: lut_out = 16'd232;
            8'd160: lut_out = 16'd234;
            8'd161: lut_out = 16'd235;
            8'd162: lut_out = 16'd237;
            8'd163: lut_out = 16'd238;
            8'd164: lut_out = 16'd239;
            8'd165: lut_out = 16'd240;
            8'd166: lut_out = 16'd241;
            8'd167: lut_out = 16'd243;
            8'd168: lut_out = 16'd244;
            8'd169: lut_out = 16'd244;
            8'd170: lut_out = 16'd245;
            8'd171: lut_out = 16'd246;
            8'd172: lut_out = 16'd247;
            8'd173: lut_out = 16'd248;
            8'd174: lut_out = 16'd248;
            8'd175: lut_out = 16'd249;
            8'd176: lut_out = 16'd249;
            8'd177: lut_out = 16'd250;
            8'd178: lut_out = 16'd250;
            8'd179: lut_out = 16'd251;
            8'd180: lut_out = 16'd251;
            8'd181: lut_out = 16'd252;
            8'd182: lut_out = 16'd252;
            8'd183: lut_out = 16'd252;
            8'd184: lut_out = 16'd253;
            8'd185: lut_out = 16'd253;
            8'd186: lut_out = 16'd253;
            8'd187: lut_out = 16'd253;
            8'd188: lut_out = 16'd254;
            8'd189: lut_out = 16'd254;
            8'd190: lut_out = 16'd254;
            8'd191: lut_out = 16'd254;
            8'd192: lut_out = 16'd254;
            8'd193: lut_out = 16'd254;
            8'd194: lut_out = 16'd255;
            8'd195: lut_out = 16'd255;
            8'd196: lut_out = 16'd255;
            8'd197: lut_out = 16'd255;
            8'd198: lut_out = 16'd255;
            8'd199: lut_out = 16'd255;
            8'd200: lut_out = 16'd255;
            8'd201: lut_out = 16'd255;
            8'd202: lut_out = 16'd255;
            8'd203: lut_out = 16'd255;
            8'd204: lut_out = 16'd255;
            8'd205: lut_out = 16'd255;
            8'd206: lut_out = 16'd256;
            8'd207: lut_out = 16'd256;
            8'd208: lut_out = 16'd256;
            8'd209: lut_out = 16'd256;
            8'd210: lut_out = 16'd256;
            8'd211: lut_out = 16'd256;
            8'd212: lut_out = 16'd256;
            8'd213: lut_out = 16'd256;
            8'd214: lut_out = 16'd256;
            8'd215: lut_out = 16'd256;
            8'd216: lut_out = 16'd256;
            8'd217: lut_out = 16'd256;
            8'd218: lut_out = 16'd256;
            8'd219: lut_out = 16'd256;
            8'd220: lut_out = 16'd256;
            8'd221: lut_out = 16'd256;
            8'd222: lut_out = 16'd256;
            8'd223: lut_out = 16'd256;
            8'd224: lut_out = 16'd256;
            8'd225: lut_out = 16'd256;
            8'd226: lut_out = 16'd256;
            8'd227: lut_out = 16'd256;
            8'd228: lut_out = 16'd256;
            8'd229: lut_out = 16'd256;
            8'd230: lut_out = 16'd256;
            8'd231: lut_out = 16'd256;
            8'd232: lut_out = 16'd256;
            8'd233: lut_out = 16'd256;
            8'd234: lut_out = 16'd256;
            8'd235: lut_out = 16'd256;
            8'd236: lut_out = 16'd256;
            8'd237: lut_out = 16'd256;
            8'd238: lut_out = 16'd256;
            8'd239: lut_out = 16'd256;
            8'd240: lut_out = 16'd256;
            8'd241: lut_out = 16'd256;
            8'd242: lut_out = 16'd256;
            8'd243: lut_out = 16'd256;
            8'd244: lut_out = 16'd256;
            8'd245: lut_out = 16'd256;
            8'd246: lut_out = 16'd256;
            8'd247: lut_out = 16'd256;
            8'd248: lut_out = 16'd256;
            8'd249: lut_out = 16'd256;
            8'd250: lut_out = 16'd256;
            8'd251: lut_out = 16'd256;
            8'd252: lut_out = 16'd256;
            8'd253: lut_out = 16'd256;
            8'd254: lut_out = 16'd256;
            8'd255: lut_out = 16'd256;
            default: lut_out = 16'd128;
        endcase
    end

    // Handle saturation for inputs outside [-8, 8]
    always @(*) begin
        if (x < -16'sd2048)
            y = 16'd0;
        else if (x > 16'sd2047)
            y = 16'd256;
        else
            y = lut_out;
    end

endmodule

//==============================================================================
// ReLU Module - Simple comparison
//==============================================================================
module relu (
    input  wire signed [15:0] x,
    output wire signed [15:0] y
);
    assign y = (x[15] == 1'b0) ? x : 16'd0;  // If positive, pass through
endmodule
