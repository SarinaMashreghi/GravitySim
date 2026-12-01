// Wall bounce for one axis - mirror velocity
// rev = 1: time runs backwards (negative dt), so the position moves against the velocity
module wall_reflect #(
    parameter DATA_WIDTH = 40
)(pos, vel, lo, hi, rev, vel_out);
    input wire signed [DATA_WIDTH-1:0] pos, vel, lo, hi;
    input wire rev;
    output wire signed [DATA_WIDTH-1:0] vel_out;

    wire to_lo = rev ? (vel > 0) : (vel < 0);   // moving towards the low wall
    wire to_hi = rev ? (vel < 0) : (vel > 0);   // moving towards the high wall
    wire hit = ((pos < lo) && to_lo) || ((pos > hi) && to_hi);

    assign vel_out = hit ? -vel : vel;

endmodule
