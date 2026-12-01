`timescale 1ns / 1ps

// nbody_core: N bodies, one step at a time
// 2 bodies, 6 steps (forces and integration)
module testbench ( );

	parameter CLOCK_PERIOD = 10;
    parameter N = 4;
    parameter PAR = 0;   // 0: nbody_core (serial), 1: nbody_core_parallel
    parameter DW = 40;
    parameter FRAC = 28;
    parameter real EPS = 4.0;  // same as sw script
    parameter real DT = 2684355.0 / 2.0**28; // must equal dt below
    parameter real TOL = 3.0; // allowed error percentage
    parameter real ABS_TOL = 1.0e-7;
    parameter STEPS = 9;
    parameter TIMEOUT = 2000;  // cycles to wait for valid_out

    reg CLOCK_50, resetn, valid_in;
    integer na;                       // active bodies, changed between steps
    wire [$clog2(N+1)-1:0] n_active = na;
    reg  signed [N*DW-1:0] x, y, vx, vy, gm;
    wire signed [DW-1:0] dt = 2684355;              // DT in Q11.28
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

    // reference model: expected change of every value, from the current input state
    real e_dvx [0:N-1], e_dvy [0:N-1], e_dx [0:N-1], e_dy [0:N-1];

    task reference;
        integer i, j;
        real dx, dy, r2, den, axs, ays, vxn, vyn;
        begin
            for (i = 0; i < na; i = i + 1) begin
                axs = 0.0; ays = 0.0;
                for (j = 0; j < na; j = j + 1) begin
                    dx = getr(x, j) - getr(x, i);
                    dy = getr(y, j) - getr(y, i);
                    r2 = dx * dx + dy * dy;
                    den = (r2 + EPS) ** 1.5;
                    axs = axs + getr(gm, j) * dx / den;
                    ays = ays + getr(gm, j) * dy / den;
                end
                vxn = getr(vx, i) + axs * DT;
                vyn = getr(vy, i) + ays * DT;
                e_dvx[i] = vxn - getr(vx, i);
                e_dvy[i] = vyn - getr(vy, i);
                e_dx[i]  = vxn * DT;
                e_dy[i]  = vyn * DT;
            end
        end
    endtask


    integer fails, checks;
    real max_pct;                      // largest relative error seen on values big enough to judge in %
    localparam real PCT_MIN = 1.0e-5;  // below this |exact| only the absolute error is shown
    task check;
        input real hw, ex;
        input [8*4-1:0] name;
        real err, aerr, aex, lim, pct;
        begin
            err  = hw - ex;
            aerr = (err < 0) ? -err : err;
            aex  = (ex < 0) ? -ex : ex;
            lim  = aex * TOL / 100.0 + ABS_TOL;
            checks = checks + 1;
            if (aerr > lim) fails = fails + 1;

            if (aex >= PCT_MIN) begin
                pct = 100.0 * err / ex;
                if ((pct < 0 ? -pct : pct) > max_pct) max_pct = (pct < 0 ? -pct : pct);
                $display("    %0s  hw = %13.6e   exact = %13.6e   err = %11.3e  (%8.3f %%)   %0s",
                         name, hw, ex, err, pct, (aerr > lim) ? "FAIL" : "ok");
            end else begin
                $display("    %0s  hw = %13.6e   exact = %13.6e   err = %11.3e  (abs tol)    %0s",
                         name, hw, ex, err, (aerr > lim) ? "FAIL" : "ok");
            end
        end
    endtask

    // run one step
    reg timed_out;
    task run_step;
        input integer s;
        integer k, cyc;
        begin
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
                timed_out = 1;
            end else begin
                $display("");
                $display("step %0d: valid_out after %0d cycles", s, cyc);
                for (k = 0; k < na; k = k + 1) begin
                    $display("  body %0d  (change in this step, hardware vs reference)", k);
                    check(getr(vx_next, k) - getr(vx, k), e_dvx[k], "dvx ");
                    check(getr(vy_next, k) - getr(vy, k), e_dvy[k], "dvy ");
                    check(getr(x_next, k) - getr(x, k), e_dx[k], "dx  ");
                    check(getr(y_next, k) - getr(y, k), e_dy[k], "dy  ");
                    $display("    new state: x = %10.4f  y = %10.4f  vx = %10.6f  vy = %10.6f",
                             getr(x_next, k), getr(y_next, k), getr(vx_next, k), getr(vy_next, k));
                end
                // load the new state
                for (k = 0; k < na; k = k + 1) begin
                    x[k*DW +: DW]  = x_next[k*DW +: DW];
                    y[k*DW +: DW]  = y_next[k*DW +: DW];
                    vx[k*DW +: DW] = vx_next[k*DW +: DW];
                    vy[k*DW +: DW] = vy_next[k*DW +: DW];
                end
            end
        end
    endtask

    integer s;
    initial begin
        fails = 0; checks = 0; max_pct = 0.0;
        timed_out = 0;
        valid_in <= 0;
        x = 0; y = 0; vx = 0; vy = 0; gm = 0;

        wait (resetn == 1'b1);
        repeat (3) @(posedge CLOCK_50);

        // body k:      x      y      vx     vy     G*m
        setbody(0,   100.0, 100.0, -0.05,  0.00,  80.0);
        setbody(1,   130.0, 140.0,  0.00,  0.10,  40.0);
        // unused slots: huge garbage mass close to the others, must be ignored
        setbody(2,   105.0, 102.0,  0.30,  0.30, 900.0);
        setbody(3,   120.0, 120.0, -0.30,  0.30, 900.0);
        na = 2;
        for (s = 0; s < STEPS && !timed_out; s = s + 1) begin
            if (s == 3) begin   // "spawn" body 2
                na = 3;
                setbody(2, 70.0, 150.0, 0.0, 0.0, 30.0);
            end
            if (s == 6) begin   // "spawn" body 3
                na = 4;
                setbody(3, 160.0, 90.0, 0.0, 0.0, 20.0);
            end
            run_step(s);
        end

        $display("");
        $display("%0d checks, largest relative error %0.3f %% (tolerance %0.1f %% + %0.1e abs)", checks, max_pct, TOL, ABS_TOL);
        if (fails == 0) $display("PASS: %0d steps within tolerance", STEPS);
        else            $display("FAIL: %0d of %0d checks outside tolerance", fails, checks);
        $stop;
    end

    generate if (PAR == 0) begin : g_serial
        nbody_core #(.N(N)) U1 (
            .clk(CLOCK_50), .resetn(resetn),
            .x(x), .y(y), .gm(gm), .vx(vx), .vy(vy), .dt(dt),
            .x_next(x_next), .y_next(y_next), .vx_next(vx_next), .vy_next(vy_next),
            .valid_in(valid_in), .valid_out(valid_out), .n_active(n_active));
    end else begin : g_par
        nbody_core_parallel #(.N(N)) U1 (
            .clk(CLOCK_50), .resetn(resetn),
            .x(x), .y(y), .gm(gm), .vx(vx), .vy(vy), .dt(dt),
            .x_next(x_next), .y_next(y_next), .vx_next(vx_next), .vy_next(vy_next),
            .valid_in(valid_in), .valid_out(valid_out), .n_active(n_active));
    end endgenerate

endmodule
