module nbody_core #(
    parameter N = 8, // number of bodies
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
    x_next,
    y_next,
    vx_next,
    vy_next,
    valid_in,
    valid_out
);
    input wire clk, resetn, valid_in;
    input wire signed [N*DATA_WIDTH-1:0] x, y, gm, vx, vy;
    output reg signed [N*DATA_WIDTH-1:0] x_next, y_next, vx_next, vy_next;
    output reg valid_out;
    wire signed [N*ACC_WIDTH-1:0] ax, ay;
    wire signed [N*ACC_WIDTH-1:0] ax_sum, ay_sum;

    localparam IW = (N > 1) ? $clog2(N) : 1; // index width, N=1 would give a zero-width counter
    reg [IW-1:0] counter;
    reg [2:0] state;
    localparam IDLE = 3'd0, SWEEP = 3'd1, DRAIN = 3'd2, INTEGRATE = 3'd3, CAPTURE = 3'd4;

    // per-body status
    wire [N-1:0] force_valid, integ_valid;
    reg [$clog2(N+1)-1:0] recv; // number of force results accumulated

    wire clear = (state == IDLE); // accumulators held at 0 in IDLE
    wire start_integration = (state == INTEGRATE); // enable for the integrators

    always @(posedge clk) begin
        if(!resetn) begin
            state <= IDLE;
            recv <= 0;
        end else begin
            // all PEs run in lockstep, so PE 0's valid stands for all of them
            if (state == IDLE)
                recv <= 0;
            else if (force_valid[0])
                recv <= recv + 1;

            case(state)
                IDLE: begin
                    counter <= 0;
                    if(valid_in)
                        state <= SWEEP;
                end
                SWEEP: begin
                    if(valid_in) begin
                        counter <= counter + 1;
                        if (counter == N-1)
                            state <= DRAIN;
                    end else begin
                        state <= IDLE;
                    end
                end
                DRAIN: begin
                    // this edge adds the N-th term, so the sums are final next cycle
                    if (force_valid[0] && recv == N-1)
                        state <= INTEGRATE;
                end
                INTEGRATE: begin
                    // integrator outputs are valid next cycle
                    state <= CAPTURE;
                end
                CAPTURE: begin
                    state <= IDLE; // back to IDLE
                end
            endcase
        end
    end

    // select j side once
    reg signed [DATA_WIDTH-1:0] xj, yj, gmj;
    reg pe_valid;

    always @(posedge clk) begin
        xj <= x[counter*DATA_WIDTH +: DATA_WIDTH];
        yj <= y[counter*DATA_WIDTH +: DATA_WIDTH];
        gmj <= gm[counter*DATA_WIDTH +: DATA_WIDTH];
        pe_valid <= resetn && (state == SWEEP);
    end

    // integrator outputs, latched into x_next etc
    wire signed [N*DATA_WIDTH-1:0] x_int, y_int, vx_int, vy_int;

    genvar i;
    generate
        for(i = 0; i<N; i=i+1) begin: gen_pos_update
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
                .clear(clear),
                .enable(force_valid[i]),
                .ax_in(ax[i*ACC_WIDTH +: ACC_WIDTH]),
                .ay_in(ay[i*ACC_WIDTH +: ACC_WIDTH]),
                .ax_sum(ax_sum[i*ACC_WIDTH +: ACC_WIDTH]),
                .ay_sum(ay_sum[i*ACC_WIDTH +: ACC_WIDTH])
            );

            // todo: replace with one integrator
            euler_integrator u_integrator(
                .clk(clk),
                .resetn(resetn),
                .enable(start_integration),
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

    // capture the next-state values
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
                x_next <= x_int;
                y_next <= y_int;
                vx_next <= vx_int;
                vy_next <= vy_int;
            end
        end
    end

endmodule