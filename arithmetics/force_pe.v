// Force processing unit: compute acceleration due to gravity between object i and j.
// a = g_mj * (dx, dy) / (r^2 + eps)^(3/2),  g_mj = G * m_j (pre-multiplied)
// LATENCY = 4 cycles from valid_in to valid_out
module force_pe #(
    parameter DATA_WIDTH = 40,
    parameter FRAC_BITS = 28,
    parameter ADDR_WIDTH = 10,
    parameter ACC_WIDTH = 48,
    parameter EPSILON = 4, // softening factor (px^2), baked into the LUT: must match sw/gen_lut.py
    parameter R2_MAX = 640000, // 640^2 + 480^2
    parameter LUT_SHIFT = 40, // LUT values scaled by 2^LUT_SHIFT
    parameter EXP_MIN = 4,    // lowest octave of r2 the LUT resolves, must match sw/gen_lut.py (EXP_MIN)
    parameter MANT_BITS = 6,  // mantissa bits per octave, must match sw/gen_lut.py (MANT_BITS)
    parameter LUT_FILE = "inverse_distance.hex"
)(
    clk,
    resetn,
    valid_in,
    xi,
    yi,
    xj,
    yj,
    g_mj,
    ax,
    ay,
    valid_out
);

    input wire clk, resetn, valid_in;
    input wire signed [DATA_WIDTH-1:0] xi, yi, xj, yj, g_mj;
    output wire signed [ACC_WIDTH-1:0] ax, ay;
    output wire valid_out;

    localparam R2_PX_W = 2*DATA_WIDTH - 2*FRAC_BITS;        // integer bits of r2
    localparam E_W = $clog2(R2_PX_W);                       // width of the leading-one position
    localparam EXP_W = ADDR_WIDTH - MANT_BITS;              // address bits used for the octave
    localparam EXP_MAX = EXP_MIN + (1 << EXP_W) - 1;        // highest octave in the LUT

    // Pipeline
    //   cycle 0: delta = xj - xi                          -> delta_x_r, delta_y_r
    //   cycle 1: r2 = dx^2 + dy^2                         -> r2_d
    //   cycle 2: clamp, leading-one detect, LUT address   -> (the LUT registers the address)
    //   cycle 3: inv_r3 valid, dx_term = delta * inv_r3   -> dx_term_d
    //   cycle 4: ax = g_mj * dx_term_d, valid_out

    reg signed [DATA_WIDTH-1:0] delta_x_r, delta_y_r;    // cycle 1
    reg signed [DATA_WIDTH-1:0] delta_x_r2, delta_y_r2;  // cycle 2
    reg [2*DATA_WIDTH-1:0] r2_d;                         // cycle 2
    reg valid_s1, valid_s2;

    wire signed [DATA_WIDTH-1:0] delta_x = xj - xi;
    wire signed [DATA_WIDTH-1:0] delta_y = yj - yi;

    // raw squared distance: Q22.56
    wire [2*DATA_WIDTH-1:0] r2 = (delta_x_r * delta_x_r) + (delta_y_r * delta_y_r);

    wire [R2_PX_W-1:0] r2_px = r2_d[2*DATA_WIDTH-1:2*FRAC_BITS]; // int part to be used for LUT lookup

    wire [R2_PX_W-1:0] r2_clamped;
    wire signed [DATA_WIDTH-1:0] inv_r3;

    assign r2_clamped = (r2_px > R2_MAX) ? R2_MAX : r2_px;

    // log-spaced LUT index: {octave, mantissa}
    reg [E_W-1:0] e; // position of the leading 1 in r2_clamped
    integer k;
    always @(*) begin
        e = 0;
        for (k = 0; k < R2_PX_W; k = k + 1)
            if (r2_clamped[k]) e = k;
    end

    wire [R2_PX_W-1:0] norm = r2_clamped << ((R2_PX_W-1) - e);  // normalize: leading 1 moves to the top bit
    wire [MANT_BITS-1:0] m = norm[R2_PX_W-2 -: MANT_BITS];      // mantissa bits right after the leading 1
    wire [E_W-1:0] e_off = e - EXP_MIN;                         // e = EXP_MIN..EXP_MAX -> 0..2^EXP_W-1

    // below the first octave -> entry 0, above the last -> last entry
    wire [ADDR_WIDTH-1:0] addr = (e < EXP_MIN) ? {ADDR_WIDTH{1'b0}} :
                                 (e > EXP_MAX) ? {ADDR_WIDTH{1'b1}} :
                                 {e_off[EXP_W-1:0], m};

    wire lut_valid;

    inverse_distance_lut #(
        .ADDR_WIDTH(ADDR_WIDTH),
        .DATA_WIDTH(DATA_WIDTH),
        .INIT_FILE(LUT_FILE)
    ) dist_lut (
        .clk(clk),
        .enable(valid_s2),
        .addr(addr),
        .value(inv_r3),
        .valid(lut_valid)
    );

    // The LUT has 1 cycle latency, delay the other operands to line up with inv_r3.
    wire signed [DATA_WIDTH-1:0] dx_term;
    wire signed [DATA_WIDTH-1:0] dy_term;

    reg signed [DATA_WIDTH-1:0] delta_x_d, delta_y_d;           // cycle 3: lines up with inv_r3
    reg signed [DATA_WIDTH-1:0] g_mj_d, g_mj_d2, g_mj_d3, g_mj_d4; // cycle 4: lines up with dx_term_d
    reg signed [DATA_WIDTH-1:0] dx_term_d, dy_term_d;
    reg valid_d;

    always @(posedge clk) begin
        // cycle 1
        delta_x_r <= delta_x;
        delta_y_r <= delta_y;
        // cycle 2
        r2_d <= r2;
        delta_x_r2 <= delta_x_r;
        delta_y_r2 <= delta_y_r;
        // cycle 3
        delta_x_d <= delta_x_r2;
        delta_y_d <= delta_y_r2;
        // cycle 4
        g_mj_d <= g_mj;
        g_mj_d2 <= g_mj_d;
        g_mj_d3 <= g_mj_d2;
        g_mj_d4 <= g_mj_d3;
        
        dx_term_d <= dx_term;
        dy_term_d <= dy_term;

        if (!resetn) begin
            valid_s1 <= 1'b0;
            valid_s2 <= 1'b0;
            valid_d <= 1'b0;
        end else begin
            valid_s1 <= valid_in;
            valid_s2 <= valid_s1;
            valid_d <= lut_valid;
        end
    end

    assign valid_out = valid_d;

    wire signed [DATA_WIDTH-1:0] ax_acc;
    wire signed [DATA_WIDTH-1:0] ay_acc;

    // inv_r3 is scaled by 2^LUT_SHIFT, so shift by LUT_SHIFT to land back in Q11.28
    fixed_mult #(
        .DATA_WIDTH(DATA_WIDTH),
        .FRAC_BITS(LUT_SHIFT),
        .PRODUCT_WIDTH(DATA_WIDTH)
    ) u_dx (
        .x(delta_x_d),
        .y(inv_r3),
        .mult(dx_term)
    );

    fixed_mult #(
        .DATA_WIDTH(DATA_WIDTH),
        .FRAC_BITS(LUT_SHIFT),
        .PRODUCT_WIDTH(DATA_WIDTH)
    ) u_dy (
        .x(delta_y_d),
        .y(inv_r3),
        .mult(dy_term)
    );

    fixed_mult #(
        .DATA_WIDTH(DATA_WIDTH),
        .FRAC_BITS(FRAC_BITS),
        .PRODUCT_WIDTH(DATA_WIDTH)
    ) u_ax (
        .x(g_mj_d4),
        .y(dx_term_d),
        .mult(ax_acc)
    );

    fixed_mult #(
        .DATA_WIDTH(DATA_WIDTH),
        .FRAC_BITS(FRAC_BITS),
        .PRODUCT_WIDTH(DATA_WIDTH)
    ) u_ay (
        .x(g_mj_d4),
        .y(dy_term_d),
        .mult(ay_acc)
    );

    assign ax = ax_acc;
    assign ay = ay_acc;

endmodule
