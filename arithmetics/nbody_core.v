// time-multiplexed version with one PE to avoid high resource usage
// use only one PE, one accumulator and one integrator
module nbody_core #(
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
    wire signed [ACC_WIDTH-1:0] pe_ax, pe_ay;   // force_pe output
    wire signed [ACC_WIDTH-1:0] ax_sum, ay_sum; // accumulator output

    localparam IW = (N > 1) ? $clog2(N) : 1; // index width, N=1 would give a zero-width counter
    reg [IW-1:0] counter_i, counter_j;
    reg [1:0] state;
    localparam IDLE = 2'd0, SWEEP = 2'd1, DRAIN = 2'd2;

    wire pe_valid_out, integ_valid_out;
    reg [$clog2(N+1)-1:0] recv_j; // position of the current force result inside its group (0..N-1)

    // active body count
    reg [$clog2(N+1)-1:0] n_q;
    wire [$clog2(N+1)-1:0] n_last = n_q - 1'b1; // index of last active body

    wire first =  (recv_j == 0);
    wire last =  (recv_j == n_last);

    // new tracking index for results
    reg [IW-1:0] grp;    // index for integrator
    reg [IW-1:0] grp_d, grp_d2;  // grp one cycle later: write index for the integrator result
    reg grp_done_d; // delay grp_done
    wire grp_done = pe_valid_out && last; // the last term of body grp is added this cycle

    always @(posedge clk) begin
        if (!resetn || state == IDLE)
            grp <= 0;
        else if (grp_done)
            grp <= (grp == n_last) ? 0 : grp + 1'b1;

        grp_d <= grp; // delay one cycle
        grp_d2 <= grp_d;
        grp_done_d <= grp_done;
    end

    always @(posedge clk) begin
        if(!resetn) begin
            state <= IDLE;
            recv_j <= 0;
            counter_i <= 0;
            counter_j <= 0;
        end else begin
            if (state == IDLE)
                recv_j <= 0;
            else if (pe_valid_out)
                recv_j <= last ? 0 : recv_j + 1'b1;

            case(state)
                IDLE: begin
                    counter_i <= 0;
                    counter_j <= 0;
                    if(valid_in)
                        state <= SWEEP;
                end
                SWEEP: begin
                    if (counter_j != n_last)
                        counter_j <= counter_j + 1;
                    else begin
                        if(counter_i != n_last) begin
                            counter_i <= counter_i + 1;
                            counter_j <= 0;
                        end else begin
                            // end of pairs
                            state <= DRAIN;
                        end 
                    end
                end
                DRAIN: begin
                    // this edge adds the N-th term, so the sums are final next cycle
                    if (integ_valid_out && grp_d2 == n_last)
                        state <= IDLE;
                end
            endcase
        end
    end

    // select i side (outer loop)
    reg signed [DATA_WIDTH-1:0] xi, yi;

    always @(posedge clk) begin
        xi <= x[counter_i*DATA_WIDTH +: DATA_WIDTH];
        yi <= y[counter_i*DATA_WIDTH +: DATA_WIDTH];  
    end

    // select j side
    reg signed [DATA_WIDTH-1:0] xj, yj, gmj;
    reg pe_valid;

    always @(posedge clk) begin
        xj <= x[counter_j*DATA_WIDTH +: DATA_WIDTH];
        yj <= y[counter_j*DATA_WIDTH +: DATA_WIDTH];
        gmj <= gm[counter_j*DATA_WIDTH +: DATA_WIDTH];
        pe_valid <= resetn && (state == SWEEP);
    end

    // sample dt on step start
    reg signed [DATA_WIDTH-1:0] dt_q;
    always @(posedge clk) begin
        if (state == IDLE) begin
            dt_q <= dt;
            n_q <= (n_active == 0) ? 1 : n_active;
        end
    end

    // integrator outputs, latched into x_next etc
    wire signed [DATA_WIDTH-1:0] x_int, y_int, vx_int, vy_int; // one body at a time
    
    force_pe #(.DATA_WIDTH(DATA_WIDTH),
                .ACC_WIDTH(ACC_WIDTH)) u_force_pe (
        .clk(clk),
        .resetn(resetn),
        .valid_in(pe_valid),
        .xi(xi),
        .yi(yi),
        .xj(xj),
        .yj(yj),
        .g_mj(gmj),
        .ax(pe_ax),
        .ay(pe_ay),
        .valid_out(pe_valid_out)
    );

    force_accumulator u_acc(
        .clk(clk),
        .resetn(resetn),
        .first(first),
        .enable(pe_valid_out),
        .ax_in(pe_ax),
        .ay_in(pe_ay),
        .ax_sum(ax_sum),
        .ay_sum(ay_sum)
    );

    // state of the body whose group just finished (grp), not the one being issued (counter_i)
    euler_integrator u_integrator(
        .clk(clk),
        .resetn(resetn),
        .enable(grp_done_d),
        .dt(dt_q),
        .x(x[grp_d*DATA_WIDTH +: DATA_WIDTH]),
        .y(y[grp_d*DATA_WIDTH +: DATA_WIDTH]),
        .vx(vx[grp_d*DATA_WIDTH +: DATA_WIDTH]),
        .vy(vy[grp_d*DATA_WIDTH +: DATA_WIDTH]),
        .ax(ax_sum),
        .ay(ay_sum),
        .x_next(x_int),
        .y_next(y_int),
        .vx_next(vx_int),
        .vy_next(vy_int),
        .valid_out(integ_valid_out)
    );

    // capture the next-state values
    always @(posedge clk) begin
        if (!resetn) begin
            x_next <= 0;
            y_next <= 0;
            vx_next <= 0;
            vy_next <= 0;
            valid_out <= 1'b0;
        end else begin
            // one body per integrator result
            valid_out <= integ_valid_out && (grp_d2 == n_last);
            if (integ_valid_out) begin
                x_next[grp_d2*DATA_WIDTH +: DATA_WIDTH] <= x_int;
                y_next[grp_d2*DATA_WIDTH +: DATA_WIDTH] <= y_int;
                vx_next[grp_d2*DATA_WIDTH +: DATA_WIDTH] <= vx_int;
                vy_next[grp_d2*DATA_WIDTH +: DATA_WIDTH] <= vy_int;
            end
        end
    end

endmodule