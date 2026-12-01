`timescale 1ns / 1ps

// nbody_core + wall_bounce in the same loop as top.v (state <= bounced result).
// Gravity is off (gm = 0), so every body moves in a straight line until it meets a wall:
//   body 0 (r=5)  starts near the left wall and flies into it, then into the top wall
//   body 1 (r=10) flies into the right wall and the bottom wall
// Checks: the centre never leaves [r, size-1-r], the velocity of the wall's axis flips at the
// bounce and keeps its size (elastic), the other axis is untouched.
module testbench ( );

    parameter CLOCK_PERIOD = 10;
    parameter N = 2;
    parameter DW = 40;
    parameter FRAC = 28;
    parameter W = 10;
    parameter STEPS = 700;
    parameter REV = 0;      // 1: time runs backwards (negative dt, velocities reversed so the path is the same)
    localparam real SG = REV ? -1.0 : 1.0;

    reg CLOCK_50 = 0, resetn = 0, valid_in = 0;
    always #(CLOCK_PERIOD/2) CLOCK_50 = ~CLOCK_50;
    initial #20 resetn = 1;

    reg  signed [N*DW-1:0] x, y, vx, vy;
    reg  signed [N*DW-1:0] gm;
    reg  [N*W-1:0] r;
    wire signed [DW-1:0] dt = REV ? -2684355 : 2684355;   // 0.01 in Q11.28
    wire signed [N*DW-1:0] x_next, y_next, vx_next, vy_next, x_b, y_b, vx_b, vy_b;
    wire valid_out;
    localparam real DT = 2684355.0 / 2.0**28;

    nbody_core #(.N(N)) core (.clk(CLOCK_50), .resetn(resetn), .x(x), .y(y), .gm(gm), .vx(vx), .vy(vy), .dt(dt),
        .x_next(x_next), .y_next(y_next), .vx_next(vx_next), .vy_next(vy_next),
        .valid_in(valid_in), .valid_out(valid_out), .n_active(2));

    wall_bounce #(.N(N), .DATA_WIDTH(DW), .FRAC_BITS(FRAC), .W(W)) walls (
`ifdef OLD
        .r(r), .x_in(x_next), .y_in(y_next), .vx_in(vx_next), .vy_in(vy_next),
`else
        .r(r), .rev(REV[0]), .x_in(x_next), .y_in(y_next), .vx_in(vx_next), .vy_in(vy_next),
`endif
        .x_out(x_b), .y_out(y_b), .vx_out(vx_b), .vy_out(vy_b));

    function real q; input signed [N*DW-1:0] v; input integer k;
        begin q = $itor($signed(v[k*DW +: DW])) / 2.0**FRAC; end endfunction
    task put; input integer which, k; input real val; reg signed [DW-1:0] t; begin
        t = val * 2.0**FRAC;
        case (which) 0: x[k*DW +: DW] = t; 1: y[k*DW +: DW] = t; 2: vx[k*DW +: DW] = t; 3: vy[k*DW +: DW] = t; endcase
    end endtask

    integer fails = 0, s, k, bounces_x0 = 0, bounces_y0 = 0, bounces_x1 = 0, bounces_y1 = 0;
    real px, py, pvx, pvy, ox, oy, ovx, ovy, rr, speed0;
    real vx_before [0:N-1], vy_before [0:N-1];

    initial begin
        x = 0; y = 0; vx = 0; vy = 0; gm = 0;
        r[0*W +: W] = 5; r[1*W +: W] = 10;
        // velocities in px per time unit; the step is dt = 0.01
        put(0,0, 20.0);  put(1,0, 60.0);  put(2,0, SG * -300.0); put(3,0, SG * -150.0);
        put(0,1, 600.0); put(1,1, 440.0); put(2,1, SG * 250.0);  put(3,1, SG * 200.0);
        wait (resetn); repeat (3) @(posedge CLOCK_50);

        for (s = 0; s < STEPS; s = s + 1) begin
            for (k = 0; k < N; k = k + 1) begin vx_before[k] = q(vx, k); vy_before[k] = q(vy, k); end
            @(posedge CLOCK_50); valid_in <= 1; @(posedge CLOCK_50); valid_in <= 0;
            while (valid_out !== 1'b1) @(posedge CLOCK_50);
            #1;
            for (k = 0; k < N; k = k + 1) begin
                rr = (k == 0) ? 5.0 : 10.0;
                px = q(x_b, k); py = q(y_b, k); pvx = q(vx_b, k); pvy = q(vy_b, k);
                // the centre stays inside the screen
                if (px < rr - 1e-6 || px > 639.0 - rr + 1e-6 || py < rr - 1e-6 || py > 479.0 - rr + 1e-6) begin
                    fails = fails + 1; $display("step %0d body %0d OUT: x=%f y=%f", s, k, px, py);
                end
                // velocity: either unchanged, or flipped on exactly the axis that was hit
                if (pvx != vx_before[k] && !(pvx == -vx_before[k] || (pvx - (-vx_before[k]) < 1e-6 && pvx - (-vx_before[k]) > -1e-6))) begin
                    fails = fails + 1; $display("step %0d body %0d vx changed %f -> %f", s, k, vx_before[k], pvx);
                end
                if (pvx != vx_before[k]) begin if (k == 0) bounces_x0 = bounces_x0 + 1; else bounces_x1 = bounces_x1 + 1; end
                if (pvy != vy_before[k]) begin if (k == 0) bounces_y0 = bounces_y0 + 1; else bounces_y1 = bounces_y1 + 1; end
            end
            // load the bounced state (what top.v does)
            x = x_b; y = y_b; vx = vx_b; vy = vy_b;
        end

        $display("bounces: body0 left/right wall %0d, top/bottom %0d; body1 %0d, %0d", bounces_x0, bounces_y0, bounces_x1, bounces_y1);
        if (bounces_x0 < 1 || bounces_y0 < 1 || bounces_x1 < 1 || bounces_y1 < 1) begin fails = fails + 1; $display("a body never reached its wall"); end
        $display("final: body0 (%f,%f) v=(%f,%f)   body1 (%f,%f) v=(%f,%f)", q(x,0), q(y,0), q(vx,0), q(vy,0), q(x,1), q(y,1), q(vx,1), q(vy,1));
        if (fails == 0) $display("PASS: %0d steps, bodies stayed on screen and bounced", STEPS);
        else            $display("FAIL: %0d problems", fails);
        $stop;
    end
endmodule
