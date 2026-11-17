`timescale 1ns / 1ps

// force_accumulator: sums ax_in/ay_in only while enable is high, clear resets.
// Expected: ax_sum = 1.0 -> 3.0 -> (enable low, stays 3.0) -> 2.5 -> clear -> 0
module testbench ( );

	parameter CLOCK_PERIOD = 10;
    parameter FRAC = 28;

    reg CLOCK_50, resetn, clear, enable;
    reg  signed [47:0] ax_in, ay_in;
    wire signed [47:0] ax_sum, ay_sum;

    real ax_in_r, ay_in_r, ax_sum_r, ay_sum_r;
    always @(*) begin
        ax_in_r = $itor(ax_in) / 2.0**FRAC;
        ay_in_r = $itor(ay_in) / 2.0**FRAC;
        ax_sum_r = $itor(ax_sum) / 2.0**FRAC;
        ay_sum_r = $itor(ay_sum) / 2.0**FRAC;
    end

	initial begin
        CLOCK_50 <= 1'b0;
	end // initial
	always @ (*)
	begin : Clock_Generator
		#((CLOCK_PERIOD) / 2) CLOCK_50 <= ~CLOCK_50;
	end

	initial begin
        resetn <= 1'b0;
        #10 resetn <= 1'b1;
	end // initial

	initial begin
        clear <= 0; enable <= 0; ax_in <= 0; ay_in <= 0;
        #10 enable <= 1; 
        ax_in <= 1.0 * 2.0**FRAC;  
        ay_in <= -1.0 * 2.0**FRAC;  // +1

        #10              
        ax_in <= 2.0 * 2.0**FRAC;  
        ay_in <= -2.0 * 2.0**FRAC;  // +2
        
        #10 enable <= 0; 
        ax_in <= 100.0 * 2.0**FRAC;                          // ignored
        
        #10 enable <= 1; 
        ax_in <= -0.5 * 2.0**FRAC; 
        ay_in <= 0.5 * 2.0**FRAC;   // -0.5
        
        #10 enable <= 0;
        #20 clear <= 1;                                                       // back to 0
        #10 clear <= 0;
	end // initial

    always @(posedge CLOCK_50)
        #1 $display("%0d ns: enable=%b clear=%b ax_in=%f ay_in=%f -> ax_sum=%f ay_sum=%f",
                 $time, enable, clear, ax_in_r, ay_in_r, ax_sum_r, ay_sum_r);

	force_accumulator U1 (.clk(CLOCK_50), .resetn(resetn), .clear(clear), .enable(enable),
                          .ax_in(ax_in), .ay_in(ay_in), .ax_sum(ax_sum), .ay_sum(ay_sum));

endmodule
