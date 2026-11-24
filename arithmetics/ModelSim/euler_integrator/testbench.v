`timescale 1ns / 1ps

// euler_integrator 
// step 1: x=10, v=0.5, a=1     -> v'=0.51,  x'=10.0051
//         y=0,  v=0,   a=-1    -> v'=-0.01, y'=-0.0001
// step 2: x=100, v=-2, a=-50   -> v'=-2.5,  x'=99.975
// step 3: enable low           -> outputs hold
module testbench ( );

	parameter CLOCK_PERIOD = 10;
    parameter FRAC = 28;

    reg CLOCK_50, resetn, enable;
    wire signed [39:0] dt = 2684355;   // 0.01 in Q11.28
    reg  signed [39:0] x, y, vx, vy;
    reg  signed [47:0] ax, ay;
    wire signed [39:0] x_next, y_next, vx_next, vy_next;
    wire valid_out;

    real x_next_r, y_next_r, vx_next_r, vy_next_r;
    
    always @(*) begin
        x_next_r = $itor(x_next) / 2.0**FRAC;
        y_next_r = $itor(y_next) / 2.0**FRAC;
        vx_next_r = $itor(vx_next) / 2.0**FRAC;
        vy_next_r = $itor(vy_next) / 2.0**FRAC;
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
        enable <= 0; x <= 0; y <= 0; vx <= 0; vy <= 0; ax <= 0; ay <= 0;
        #10 enable <= 1;
            x <= 10.0 * 2.0**FRAC;  
            vx <= 0.5 * 2.0**FRAC;  
            ax <= 1.0 * 2.0**FRAC;
            y <= 0;                 
            vy <= 0;               
            ay <= -1.0 * 2.0**FRAC;
        #10 x <= 100.0 * 2.0**FRAC; vx <= -2.0 * 2.0**FRAC; ax <= -50.0 * 2.0**FRAC;
        
        #10 enable <= 0;
            x <= 0; 
            vx <= 0; 
            ax <= 0;
	end // initial

    always @(posedge CLOCK_50)
        #1 $display("%0d ns: valid=%b  x'=%f vx'=%f  y'=%f vy'=%f",
                 $time, valid_out, x_next_r, vx_next_r, y_next_r, vy_next_r);

	euler_integrator U1 (.clk(CLOCK_50), .resetn(resetn), .enable(enable), .dt(dt),
                         .x(x), .y(y), .vx(vx), .vy(vy), .ax(ax), .ay(ay),
                         .x_next(x_next), .y_next(y_next), .vx_next(vx_next), .vy_next(vy_next),
                         .valid_out(valid_out));

endmodule
