// parallel version: one force_pe + accumulator + integrator per body

module nbody_core_parallel #(
    parameter N = 8, // max number of bodies
    parameter DATA_WIDTH = 40,
    parameter FRAC_BITS = 28,
    parameter ACC_WIDTH = 48
) (
    clk,
    resetn,
    x,
    y,
    gm, // G * mass of each body, Q11.28 (computed in sw)
    vx,
    vy,
    dt, // time step
    x_next,
    y_next,
    vx_next,
    vy_next,
    valid_in,
    valid_out,
    n_active // number of bodies in use
);
    input wire clk, resetn, valid_in;
    input wire [$clog2(N+1)-1:0] n_active;
    input wire signed [N*DATA_WIDTH-1:0] x, y, gm, vx, vy;
    input wire signed [DATA_WIDTH-1:0] dt;
    output reg signed [N*DATA_WIDTH-1:0] x_next, y_next, vx_next, vy_next;
    output reg valid_out;

    wire signed [N*ACC_WIDTH-1:0] ax, ay;         // force_pe outputs, one per body
    wire signed [N*ACC_WIDTH-1:0] ax_sum, ay_sum; // accumulator outputs, one per body

    localparam IW = (N > 1) ? $clog2(N) : 1;
    reg [IW-1:0] counter_j;
    reg [1:0] state;
    localparam IDLE = 2'd0, SWEEP = 2'd1, DRAIN = 2'd2;

    wire [N-1:0] force_valid, integ_valid;
    reg [$clog2(N+1)-1:0] recv; // number of force results received

    // active body count
    reg [$clog2(N+1)-1:0] n_q;
    wire [$clog2(N+1)-1:0] n_last = n_q - 1'b1; // index of last active body

    wire first = (recv == 0);
    wire last  = (recv == n_last);
    wire grp_done = force_valid[0] && last; // the last term is added this cycle
    reg grp_done_d;  // sums are final this cycle: enable the integrators

    always @(posedge clk) begin
        if (!resetn) begin
            state <= IDLE;
            recv <= 0;
            counter_j <= 0;
            grp_done_d <= 1'b0;
        end else begin
            grp_done_d <= grp_done;

            if (state == IDLE)
                recv <= 0;
            else if (force_valid[0])
                recv <= recv + 1'b1;

            case (state)
                IDLE: begin
                    counter_j <= 0;
                    if (valid_in)
                        state <= SWEEP;
                end
                SWEEP: begin
                    if (counter_j == n_last) begin
                        counter_j <= 0;
                        state <= DRAIN;
                    end else begin
                        counter_j <= counter_j + 1'b1;
                    end
                end
                DRAIN: begin
                    if (integ_valid[0])
                        state <= IDLE;
                end
                default: state <= IDLE;
            endcase
        end
    end

    reg signed [DATA_WIDTH-1:0] xj, yj, gmj;
    reg pe_valid;

    always @(posedge clk) begin
        xj <= x[counter_j*DATA_WIDTH +: DATA_WIDTH];
        yj <= y[counter_j*DATA_WIDTH +: DATA_WIDTH];
        gmj <= gm[counter_j*DATA_WIDTH +: DATA_WIDTH];
        pe_valid <= resetn && (state == SWEEP);
    end

    // sample dt on start
    reg signed [DATA_WIDTH-1:0] dt_q;
    always @(posedge clk) begin
        if (state == IDLE) begin
            dt_q <= dt;
            n_q <= (n_active == 0) ? 1 : n_active;
        end
    end

    wire signed [N*DATA_WIDTH-1:0] x_int, y_int, vx_int, vy_int;

    genvar i;
    generate
        for (i = 0; i < N; i = i + 1) begin: gen_body
            force_pe #(.DATA_WIDTH(DATA_WIDTH),
                       .ACC_WIDTH(ACC_WIDTH)) u_force_pe (
                .clk(clk),
                .resetn(resetn),
                .valid_in(pe_valid),
                .xi(x[i*DATA_WIDTH +: DATA_WIDTH]),
                .yi(y[i*DATA_WIDTH +: DATA_WIDTH]),
                .xj(xj),
                .yj(yj),
                .g_mj(gmj),
                .ax(ax[i*ACC_WIDTH +: ACC_WIDTH]),
                .ay(ay[i*ACC_WIDTH +: ACC_WIDTH]),
                .valid_out(force_valid[i])
            );

            force_accumulator u_acc(
                .clk(clk),
                .resetn(resetn),
                .first(first),
                .enable(force_valid[i]),
                .ax_in(ax[i*ACC_WIDTH +: ACC_WIDTH]),
                .ay_in(ay[i*ACC_WIDTH +: ACC_WIDTH]),
                .ax_sum(ax_sum[i*ACC_WIDTH +: ACC_WIDTH]),
                .ay_sum(ay_sum[i*ACC_WIDTH +: ACC_WIDTH])
            );

            euler_integrator u_integrator(
                .clk(clk),
                .resetn(resetn),
                .enable(grp_done_d),
                .dt(dt_q),
                .x(x[i*DATA_WIDTH +: DATA_WIDTH]),
                .y(y[i*DATA_WIDTH +: DATA_WIDTH]),
                .vx(vx[i*DATA_WIDTH +: DATA_WIDTH]),
                .vy(vy[i*DATA_WIDTH +: DATA_WIDTH]),
                .ax(ax_sum[i*ACC_WIDTH +: ACC_WIDTH]),
                .ay(ay_sum[i*ACC_WIDTH +: ACC_WIDTH]),
                .x_next(x_int[i*DATA_WIDTH +: DATA_WIDTH]),
                .y_next(y_int[i*DATA_WIDTH +: DATA_WIDTH]),
                .vx_next(vx_int[i*DATA_WIDTH +: DATA_WIDTH]),
                .vy_next(vy_int[i*DATA_WIDTH +: DATA_WIDTH]),
                .valid_out(integ_valid[i])
            );
        end
    endgenerate

    // capture the next-state values (no change for inactive slots)
    integer k;
    always @(posedge clk) begin
        if (!resetn) begin
            x_next <= 0;
            y_next <= 0;
            vx_next <= 0;
            vy_next <= 0;
            valid_out <= 1'b0;
        end else begin
            valid_out <= integ_valid[0];
            if (integ_valid[0]) begin
                for (k = 0; k < N; k = k + 1) begin
                    x_next[k*DATA_WIDTH +: DATA_WIDTH]  <= (k < n_q) ? x_int[k*DATA_WIDTH +: DATA_WIDTH]  : x[k*DATA_WIDTH +: DATA_WIDTH];
                    y_next[k*DATA_WIDTH +: DATA_WIDTH]  <= (k < n_q) ? y_int[k*DATA_WIDTH +: DATA_WIDTH]  : y[k*DATA_WIDTH +: DATA_WIDTH];
                    vx_next[k*DATA_WIDTH +: DATA_WIDTH] <= (k < n_q) ? vx_int[k*DATA_WIDTH +: DATA_WIDTH] : vx[k*DATA_WIDTH +: DATA_WIDTH];
                    vy_next[k*DATA_WIDTH +: DATA_WIDTH] <= (k < n_q) ? vy_int[k*DATA_WIDTH +: DATA_WIDTH] : vy[k*DATA_WIDTH +: DATA_WIDTH];
                end
            end
        end
    end

endmodule
