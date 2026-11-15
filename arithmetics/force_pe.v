// Force processing unit: compute acceleration due to gravity between object i and j.
// a = G * m_j * (dx, dy) / (r^2 + eps)^(3/2)
module force_pe #(
    parameter DATA_WIDTH = 32,
    parameter FRAC_BITS = 16,
    parameter ADDR_WIDTH = 10,
    parameter ACC_WIDTH = 48,
    parameter EPSILON = 131072, // 2.0 pixels in Q16.16 (2 << 16)
    parameter G = 1310,         // 0.02 in Q16.16, good starting point for VGA-space tuning
    parameter [2*DATA_WIDTH-1:0] R2_MAX = 64'd640000 //  640^2+480^2
)(
    clk,
    resetn,
    valid_in,
    xi,
    yi,
    xj,
    yj,
    mj,
    ax,
    ay,
    valid_out
);

    input wire clk, resetn, valid_in;
    input wire signed [DATA_WIDTH-1:0] xi, yi, xj, yj, mj;
    output wire signed [ACC_WIDTH-1:0] ax, ay;
    output wire valid_out;

    wire signed [DATA_WIDTH-1:0] delta_x = xi - xj;
    wire signed [DATA_WIDTH-1:0] delta_y = yi - yj;

    // raw squared distance
    wire [2*DATA_WIDTH-1:0] r2 = (delta_x * delta_x) + (delta_y * delta_y);

    wire [2*DATA_WIDTH-1:0] r2_clamped;
    wire [ADDR_WIDTH-1:0] r2_addr;
    wire signed [DATA_WIDTH-1:0] inv_r3;

    // address = normalized r2 in [0, 2^ADDR_WIDTH-1]
    // LUT stores inv_r3 = 1 / (r^2 + epsilon)^(3/2) in Q16.16
    assign r2_clamped = (r2 > R2_MAX) ? R2_MAX : r2;
    assign r2_addr = (r2_clamped * ((1 << ADDR_WIDTH) - 1)) / R2_MAX;

    inverse_distance_lut #(
        .ADDR_WIDTH(ADDR_WIDTH),
        .DATA_WIDTH(DATA_WIDTH),
        .INIT_FILE("inverse_distance.hex")
    ) dist_lut (
        .clk(clk),
        .enable(valid_in),
        .addr(r2_addr),
        .value(inv_r3),
        .valid(valid_out)
    );

    // multiply G * mj in Q16.16, then multiply by inv_r3 and the direction term
    wire signed [ACC_WIDTH-1:0] g_mj;
    wire signed [ACC_WIDTH-1:0] dx_term;
    wire signed [ACC_WIDTH-1:0] dy_term;
    wire signed [ACC_WIDTH-1:0] ax_acc;
    wire signed [ACC_WIDTH-1:0] ay_acc;

    fixed_mult #(
        .DATA_WIDTH(DATA_WIDTH),
        .FRAC_BITS(FRAC_BITS),
        .PRODUCT_WIDTH(2*DATA_WIDTH)
    ) u_g_mj (
        .x(mj),
        .y(G),
        .mult(g_mj)
    );

    fixed_mult #(
        .DATA_WIDTH(DATA_WIDTH),
        .FRAC_BITS(FRAC_BITS),
        .PRODUCT_WIDTH(2*DATA_WIDTH)
    ) u_dx (
        .x(delta_x),
        .y(inv_r3),
        .mult(dx_term)
    );

    fixed_mult #(
        .DATA_WIDTH(DATA_WIDTH),
        .FRAC_BITS(FRAC_BITS),
        .PRODUCT_WIDTH(2*DATA_WIDTH)
    ) u_dy (
        .x(delta_y),
        .y(inv_r3),
        .mult(dy_term)
    );

    fixed_mult #(
        .DATA_WIDTH(DATA_WIDTH),
        .FRAC_BITS(FRAC_BITS),
        .PRODUCT_WIDTH(2*DATA_WIDTH)
    ) u_ax (
        .x(g_mj),
        .y(dx_term),
        .mult(ax_acc)
    );

    fixed_mult #(
        .DATA_WIDTH(DATA_WIDTH),
        .FRAC_BITS(FRAC_BITS),
        .PRODUCT_WIDTH(2*DATA_WIDTH)
    ) u_ay (
        .x(g_mj),
        .y(dy_term),
        .mult(ay_acc)
    );

    assign ax = ax_acc;
    assign ay = ay_acc;

endmodule