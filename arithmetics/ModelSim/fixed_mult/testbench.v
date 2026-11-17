`timescale 1ns / 1ps

// fixed_mult in Q11.28: x * y, shifted back by FRAC_BITS.
module testbench ( );

    parameter FRAC = 28;

    reg  signed [39:0] x, y;
    wire signed [39:0] mult;

    real x_r, y_r, mult_r;
    always @(*) begin
        x_r = $itor(x) / 2.0**FRAC;
        y_r = $itor(y) / 2.0**FRAC;
        mult_r = $itor(mult) / 2.0**FRAC;
    end

	initial begin
        x <= 1.5 * 2.0**FRAC;    y <= 2.0 * 2.0**FRAC;     // 3.0
        #10 x <= -1.5 * 2.0**FRAC;                         // -3.0
        #10 x <= -0.5 * 2.0**FRAC;  y <= -0.25 * 2.0**FRAC; // 0.125
        #10 x <= 0.001 * 2.0**FRAC; y <= 1000.0 * 2.0**FRAC; // ~1.0
        #10 x <= 0;                                        // 0
        #10 x <= 1 * 2.0**FRAC;     y <= 0.3 * 2.0**FRAC;  // 1 * y = y
	end // initial

    always @(x or y)
        #1 $display("%0d ns: %f * %f = %f", $time, x_r, y_r, mult_r);

	fixed_mult #(.DATA_WIDTH(40), .FRAC_BITS(FRAC)) U1 (.x(x), .y(y), .mult(mult));

endmodule
