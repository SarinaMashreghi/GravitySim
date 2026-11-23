`timescale 1ns / 1ps

// nbody_core: N bodies, one step at a time
// simulate 2 body for 6 steps
module testbench ( );

	parameter CLOCK_PERIOD = 10;
    parameter N = 2;
    parameter DW = 40;
    parameter FRAC = 28;
    parameter real EPS = 4.0;  // same as sw script
    parameter real DT = 2684355.0 / 2.0**28; // same as euler_integrator DELTA_T
    parameter real TOL = 3.0; // allowed error percentage
    parameter real ABS_TOL = 1.0e-7; 
    parameter STEPS = 6;
    parameter TIMEOUT = 2000;  // cycles to wait for valid_out

    reg CLOCK_50, resetn, valid_in;
    reg  signed [N*DW-1:0] x, y, vx, vy, gm;
    wire signed [N*DW-1:0] x_next, y_next, vx_next, vy_next;
    wire valid_out;

	initial begin
        CLOCK_50 <= 1'b0;
	end // initial
	always @ (*)
	begin : Clock_Generator
		#((CLOCK_PERIOD) / 2) CLOCK_50 <= ~CLOCK_50;
	end

	initial begin
        resetn <= 1'b0;
        #20 resetn <= 1'b1;
	end

    // packed vector -> real
    function real getr;
        input [N*DW-1:0] v;
        input integer k;
        begin
            getr = $itor($signed(v[k*DW +: DW])) / 2.0**FRAC;
        end
    endfunction

    reg signed [DW-1:0] tmp;
    task setv;
        input integer which;
        input integer k;
        input real r;
        begin
            tmp = r * 2.0**FRAC;
            case (which)
                0: x[k*DW +: DW]  = tmp;
                1: y[k*DW +: DW]  = tmp;
                2: vx[k*DW +: DW] = tmp;
                3: vy[k*DW +: DW] = tmp;
                4: gm[k*DW +: DW] = tmp;
            endcase
        end
    endtask

    task setbody;
        input integer k;
        input real xr, yr, vxr, vyr, m_g;  // m_g = G * mass
        begin
            setv(0, k, xr); setv(1, k, yr); setv(2, k, vxr); setv(3, k, vyr); setv(4, k, m_g);
        end
    endtask

    // reference model
    real e_dvx [0:N-1], e_dvy [0:N-1], e_dx [0:N-1], e_dy [0:N-1];

    task reference;
        integer i, j;
        real dx, dy, r2, den, axs, ays, vxn, vyn;
        begin
            for (i = 0; i < N; i = i + 1) begin
                axs = 0.0; ays = 0.0;
                for (j = 0; j < N; j = j + 1) begin
                    dx = getr(x, j) - getr(x, i);
                    dy = getr(y, j) - getr(y, i);
                    r2 = dx * dx + dy * dy;
                    den = (r2 + EPS) ** 1.5;
                    axs = axs + getr(gm, j) * dx / den;
                    ays = ays + getr(gm, j) * dy / den;
                end
                e_dvx[i] = axs * DT;
                e_dvy[i] = ays * DT;
                vxn = getr(vx, i) + e_dvx[i];
                vyn = getr(vy, i) + e_dvy[i];
                e_dx[i] = vxn * DT;
                e_dy[i] = vyn * DT;
            end
        end
    endtask

    integer fails;
    task check;
        input real hw, ex;
        input integer k;
        input [8*4-1:0] name;
        real err, lim;
        begin
            err = hw - ex;
            if (err < 0) err = -err;
            lim = (ex < 0 ? -ex : ex) * TOL / 100.0 + ABS_TOL;
            if (err > lim) begin
                fails = fails + 1;
                $display("      FAIL body %0d %0s: hw=%e exact=%e", k, name, hw, ex);
            end
        end
    endtask

    // initial values
    integer s, k, cyc;
    initial begin
        fails = 0;
        valid_in <= 0;
        x = 0; y = 0; vx = 0; vy = 0; gm = 0;
        // body k:      x      y      vx     vy     G*m
        setbody(0,   100.0, 100.0, -0.05,  0.00,  80.0);
        setbody(1,   130.0, 140.0,  0.00,  0.10,  40.0);

        wait (resetn == 1'b1);
        repeat (3) @(posedge CLOCK_50);

        for (s = 0; s < STEPS; s = s + 1) begin
            reference;

            // 1-cycle start pulse
            @(posedge CLOCK_50);
            valid_in <= 1;
            @(posedge CLOCK_50);
            valid_in <= 0;

            // wait for the step to finish
            cyc = 0;
            while (valid_out !== 1'b1 && cyc < TIMEOUT) begin
                @(posedge CLOCK_50);
                cyc = cyc + 1;
            end
            if (valid_out !== 1'b1) begin
                $display("step %0d: TIMEOUT waiting for valid_out", s);
                fails = fails + 1;
                s = STEPS;
            end else begin
                $display("step %0d: valid_out after %0d cycles", s, cyc);
                for (k = 0; k < N; k = k + 1) begin
                    $display("  body %0d: dvx hw=%e exact=%e | dvy hw=%e exact=%e | dx hw=%e exact=%e | dy hw=%e exact=%e",
                        k,
                        getr(vx_next, k) - getr(vx, k), e_dvx[k],
                        getr(vy_next, k) - getr(vy, k), e_dvy[k],
                        getr(x_next, k) - getr(x, k), e_dx[k],
                        getr(y_next, k) - getr(y, k), e_dy[k]);
                    check(getr(vx_next, k) - getr(vx, k), e_dvx[k], k, "dvx");
                    check(getr(vy_next, k) - getr(vy, k), e_dvy[k], k, "dvy");
                    check(getr(x_next, k) - getr(x, k), e_dx[k], k, "dx");
                    check(getr(y_next, k) - getr(y, k), e_dy[k], k, "dy");
                end
                // load the new state
                x = x_next; y = y_next; vx = vx_next; vy = vy_next;
            end
        end

        if (fails == 0) $display("PASS: all %0d steps within +/-%0.1f%%", STEPS, TOL);
        else            $display("FAIL: %0d checks outside +/-%0.1f%%", fails, TOL);
        $stop;
    end

	nbody_core #(.N(N)) U1 (
        .clk(CLOCK_50), .resetn(resetn),
        .x(x), .y(y), .gm(gm), .vx(vx), .vy(vy),
        .x_next(x_next), .y_next(y_next), .vx_next(vx_next), .vy_next(vy_next),
        .valid_in(valid_in), .valid_out(valid_out));

endmodule
