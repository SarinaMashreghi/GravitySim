module euler_integrator #(
    parameter DATA_WIDTH = 32,
    parameter ACC_WIDTH = 48,
    parameter FRAC_BITS = 16,
    parameter DELTA_T = 655; // 0.01 in Q16.16
)(clk, resetn, enable, x, y, vx, vy, ax, ay, x_next, y_next, vx_next, vy_next);
    input wire clk, resetn, enable;

    input wire signed [DATA_WIDTH-1:0] x, y;
    input wire signed [ACC_WIDTH-1:0] ax, ay;

    output reg signed [DATA_WIDTH-1:0] x_next, y_next, vx_next, vy_next;
    output reg valid_out;

    always @(posedge clk) begin
        if(!resetn) begin
            x_next <= 0;
            y_next <= 0;
            vx_next <= 0;
            vy_next <= 0;
            valid_out <= 0;
        end else  if (enable) begin
            vx_next <= vx + DELTA_T * ax;
            vy_next <= vy + DELTA_T * ay;
            x_next <= x + DELTA_T * vx;
            y_next <= y + DELTA_T * vy;
            valid_out <= 1;
        end else begin
            valid_out <= 0;
        end
    end 

endmodule