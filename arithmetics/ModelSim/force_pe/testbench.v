`timescale 1ns / 1ps

// force_pe: acceleration of body i  due to body j
// a = G * mj * dx / (r^2 + EPS)^(3/2)

module testbench ( );

	parameter CLOCK_PERIOD = 10;
    parameter FRAC = 28;
    parameter real G = 5368709.0 / 2.0**28;   // same as force_pe G
    parameter real EPS = 4.0;
    parameter real M = 1000.0;

    reg CLOCK_50, resetn, valid_in;
    reg  signed [39:0] xi, yi, xj, yj, mj;
    wire signed [47:0] ax, ay;
    wire valid_out;

    real ax_r, ay_r;
    always @(*) begin
        // convert to verilog floating point
        ax_r = $itor(ax) / 2.0**FRAC;
        ay_r = $itor(ay) / 2.0**FRAC;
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

    // body j offset from body i, one pair per cycle
    real dx, dy;
    task send(input real ox, input real oy);
        begin
            // place body j at (100+ox, 100+oy)
            dx = ox; 
            dy = oy;
            xj <= (100.0 + ox) * 2.0**FRAC;
            yj <= (100.0 + oy) * 2.0**FRAC;
            #10; // wait one clk
        end
    endtask

	initial begin
        valid_in <= 0;
        xi <= 100.0 * 2.0**FRAC; yi <= 100.0 * 2.0**FRAC; mj <= M * 2.0**FRAC;
        xj <= 0; yj <= 0;
        #10 valid_in <= 1;
        send( 300, 0); 
        send(-300, 0); 
        send(0, 300); 
        send(0, -300);
        send(30, 0); 
        send(50, 0); 
        send(100, 0); 
        send(200, 0); 
        send(400, 0);
        valid_in <= 0;
	end // initial

    real r2, ex, ey;
    always @(posedge CLOCK_50) begin
        #1;
        if (valid_out) begin
            r2 = dx * dx + dy * dy;
            ex = G * M * dx / ((r2 + EPS) ** 1.5);
            ey = G * M * dy / ((r2 + EPS) ** 1.5);
            $display("%0d ns: dx=%4.0f dy=%4.0f  hw ax=%e ay=%e  exact ax=%e ay=%e  err=%5.1f%%",
                     $time, dx, dy, ax_r, ay_r, ex, ey,
                     100.0 * ((ax_r + ay_r) - (ex + ey)) / (ex + ey));
        end
    end

	force_pe #(.LUT_FILE("./inverse_distance.hex")) U1 (
        .clk(CLOCK_50), .resetn(resetn), .valid_in(valid_in),
        .xi(xi), .yi(yi), .xj(xj), .yj(yj), .mj(mj),
        .ax(ax), .ay(ay), .valid_out(valid_out));

endmodule
