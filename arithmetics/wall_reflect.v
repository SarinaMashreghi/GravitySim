// Wall bounce for one axis - mirror velocity
module wall_reflect #(
    parameter DATA_WIDTH = 40
)(pos, vel, lo, hi, vel_out);
    input wire signed [DATA_WIDTH-1:0] pos, vel, lo, hi;
    output wire signed [DATA_WIDTH-1:0] vel_out;

    wire hit = ((pos < lo) && (vel < 0)) || ((pos > hi) && (vel > 0));

    assign vel_out = hit ? -vel : vel;

endmodule
