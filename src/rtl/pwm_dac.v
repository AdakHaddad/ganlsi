//==============================================================================
// PWM DAC Module - Verilog-2001
// Converts 8-bit sample values to 1-bit PWM output
// Target: Basys 3 (Artix-7) - 29th LSI Design Contest
//
// At 100 MHz clock, 8-bit PWM: period = 256 cycles = 2.56 us
// External RC low-pass filter converts PWM to analog audio
//==============================================================================

module pwm_dac (
    input  wire       clk,
    input  wire       rst_n,
    input  wire [7:0] sample,     // 8-bit unsigned audio sample
    output reg        pwm_out     // 1-bit PWM output
);

    reg [7:0] counter;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            counter <= 8'd0;
            pwm_out <= 1'b0;
        end else begin
            counter <= counter + 8'd1;
            pwm_out <= (sample > counter) ? 1'b1 : 1'b0;
        end
    end

endmodule
