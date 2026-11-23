`timescale 1ns / 1ps

// force_pe: acceleration of body i  due to body j
// a = G * mj * dx / (r^2 + EPS)^(3/2)
// The DUT takes g_mj = G * mj (Q11.28), so the testbench builds that from G and the per-pair mass.
// Expected values are queued when a pair is sent and checked when valid_out comes back, so the
// check does not depend on the pipeline latency and works with bubbles between pairs.

module testbench ( );

	parameter CLOCK_PERIOD = 10;
    parameter FRAC = 28;
    parameter real G = 5368709.0 / 2.0**28;   // 0.02, applied here because force_pe takes G*m
    parameter real EPS = 4.0;                 // must match force_pe EPSILON / sw/gen_lut.py
    parameter real TOL = 5.0;                 // allowed error in %, the LUT is only ~2% accurate
    parameter NUM_PAIRS = 9;                  // pairs sent below

    reg CLOCK_50, resetn, valid_in;
    reg  signed [39:0] xi, yi, xj, yj, g_mj;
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

    // scoreboard: what was sent, in order
    real q_dx [0:NUM_PAIRS-1];
    real q_dy [0:NUM_PAIRS-1];
    real q_m  [0:NUM_PAIRS-1];
    integer wr, rd, fails;

    // body j offset from body i with mass m, one pair per cycle
    task send(input real ox, input real oy, input real m);
        begin
            // place body j at (100+ox, 100+oy)
            xj <= (100.0 + ox) * 2.0**FRAC;
            yj <= (100.0 + oy) * 2.0**FRAC;
            g_mj <= G * m * 2.0**FRAC;
            valid_in <= 1;
            q_dx[wr] = ox;
            q_dy[wr] = oy;
            q_m[wr] = m;
            wr = wr + 1;
            #(CLOCK_PERIOD); // wait one clk
        end
    endtask

    // one cycle with valid_in low (the pipeline must not mix data across it)
    task bubble;
        begin
            valid_in <= 0;
            #(CLOCK_PERIOD);
        end
    endtask

	initial begin
        wr = 0; rd = 0; fails = 0;
        valid_in <= 0;
        xi <= 100.0 * 2.0**FRAC; yi <= 100.0 * 2.0**FRAC;
        xj <= 0; yj <= 0; g_mj <= 0;
        #20;
        // different masses per pair: a misaligned g_mj shows up as a large error
        send( 300,    0, 1000);
        send(-300,    0,  250);
        send(   0,  300, 1000);
        send(   0, -300, 2000);
        send(  30,    0, 1000);
        bubble;
        send(  50,    0,  500);
        send( 100,    0, 1000);
        send( 200,    0,  100);
        send( 400,    0, 1000);
        valid_in <= 0;
	end // initial

    real dx, dy, m, r2, ex, ey, err;
    always @(posedge CLOCK_50) begin
        #1;
        if (valid_out) begin
            dx = q_dx[rd];
            dy = q_dy[rd];
            m  = q_m[rd];
            rd = rd + 1;
            r2 = dx * dx + dy * dy;
            ex = G * m * dx / ((r2 + EPS) ** 1.5);
            ey = G * m * dy / ((r2 + EPS) ** 1.5);
            err = 100.0 * ((ax_r + ay_r) - (ex + ey)) / (ex + ey);
            if (err > TOL || err < -TOL) fails = fails + 1;
            $display("%0d ns: dx=%4.0f dy=%4.0f m=%5.0f  hw ax=%e ay=%e  exact ax=%e ay=%e  err=%5.1f%%",
                     $time, dx, dy, m, ax_r, ay_r, ex, ey, err);
            if (rd == NUM_PAIRS)
                $display("done: %0d/%0d pairs outside +/-%0.1f%%", fails, NUM_PAIRS, TOL);
        end
    end

	force_pe #(.LUT_FILE("./inverse_distance.hex")) U1 (
        .clk(CLOCK_50), .resetn(resetn), .valid_in(valid_in),
        .xi(xi), .yi(yi), .xj(xj), .yj(yj), .g_mj(g_mj),
        .ax(ax), .ay(ay), .valid_out(valid_out));

endmodule
