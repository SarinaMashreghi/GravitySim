// Screen edge bounce for all bodies (applied to the result of one physics step)
module wall_bounce #(
    parameter N = 8,
    parameter DATA_WIDTH = 40,
    parameter FRAC_BITS = 28,
    parameter W = 10, // width of a radius
    parameter COLS = 640,
    parameter ROWS = 480
)(
    r, rev,
    x_in, y_in, vx_in, vy_in,
    x_out, y_out, vx_out, vy_out
);
    input wire [N*W-1:0] r;
    input wire rev;   // time runs backwards
    input wire signed [N*DATA_WIDTH-1:0] x_in, y_in, vx_in, vy_in;
    output wire signed [N*DATA_WIDTH-1:0] x_out, y_out, vx_out, vy_out;

    localparam PAD = DATA_WIDTH - FRAC_BITS - W;   // zero bits above the pixel value, 2 for Q11.28

    genvar g;
    generate
        for (g = 0; g < N; g = g + 1) begin: body
            wire [W-1:0] rg = r[g*W +: W];

            // allowed range of the centre, in Q11.28
            wire signed [DATA_WIDTH-1:0] lo = {{PAD{1'b0}}, rg, {FRAC_BITS{1'b0}}};
            wire signed [DATA_WIDTH-1:0] hi_x = {{PAD{1'b0}}, (COLS - 1 - rg), {FRAC_BITS{1'b0}}};
            wire signed [DATA_WIDTH-1:0] hi_y = {{PAD{1'b0}}, (ROWS - 1 - rg), {FRAC_BITS{1'b0}}};

            wire signed [DATA_WIDTH-1:0] px = x_in[g*DATA_WIDTH +: DATA_WIDTH];
            wire signed [DATA_WIDTH-1:0] py = y_in[g*DATA_WIDTH +: DATA_WIDTH];
            wire signed [DATA_WIDTH-1:0] vx = vx_in[g*DATA_WIDTH +: DATA_WIDTH];
            wire signed [DATA_WIDTH-1:0] vy = vy_in[g*DATA_WIDTH +: DATA_WIDTH];

            wall_reflect #(.DATA_WIDTH(DATA_WIDTH)) u_wx (
                .pos(px), .vel(vx), .lo(lo), .hi(hi_x), .rev(rev), .vel_out(vx_out[g*DATA_WIDTH +: DATA_WIDTH]));
            wall_reflect #(.DATA_WIDTH(DATA_WIDTH)) u_wy (
                .pos(py), .vel(vy), .lo(lo), .hi(hi_y), .rev(rev), .vel_out(vy_out[g*DATA_WIDTH +: DATA_WIDTH]));

            // keep the centre inside the allowed range
            assign x_out[g*DATA_WIDTH +: DATA_WIDTH] = (px < lo) ? lo : (px > hi_x) ? hi_x : px;
            assign y_out[g*DATA_WIDTH +: DATA_WIDTH] = (py < lo) ? lo : (py > hi_y) ? hi_y : py;
        end
    endgenerate

endmodule
