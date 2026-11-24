// Semi-implicit (symplectic) Euler: velocity first, then position with the NEW
// All values in Q11.28 (DATA_WIDTH = 40)
module euler_integrator #(
    parameter DATA_WIDTH = 40,
    parameter ACC_WIDTH = 48,
    parameter FRAC_BITS = 28
)(clk, resetn, enable, dt, x, y, vx, vy, ax, ay, x_next, y_next, vx_next, vy_next, valid_out);
    input wire clk, resetn, enable;

    // time step in Q11.28
    input wire signed [DATA_WIDTH-1:0] dt;

    input wire signed [DATA_WIDTH-1:0] x, y, vx, vy;
    input wire signed [ACC_WIDTH-1:0] ax, ay;

    output reg signed [DATA_WIDTH-1:0] x_next, y_next, vx_next, vy_next;
    output reg valid_out;

    // full-width products, then shift back to Q11.28
    wire signed [ACC_WIDTH+DATA_WIDTH-1:0] dvx = ax * dt;
    wire signed [ACC_WIDTH+DATA_WIDTH-1:0] dvy = ay * dt;
    wire signed [DATA_WIDTH-1:0] vx_new = vx + (dvx >>> FRAC_BITS);
    wire signed [DATA_WIDTH-1:0] vy_new = vy + (dvy >>> FRAC_BITS);

    wire signed [2*DATA_WIDTH-1:0] dx = vx_new * dt;
    wire signed [2*DATA_WIDTH-1:0] dy = vy_new * dt;

    always @(posedge clk) begin
        if(!resetn) begin
            x_next <= 0;
            y_next <= 0;
            vx_next <= 0;
            vy_next <= 0;
            valid_out <= 0;
        end else  if (enable) begin
            vx_next <= vx_new;
            vy_next <= vy_new;
            x_next <= x + (dx >>> FRAC_BITS);
            y_next <= y + (dy >>> FRAC_BITS);
            valid_out <= 1;
        end else begin
            valid_out <= 0;
        end
    end

endmodule
