module force_accumulator #(
    parameter DATA_WIDTH = 48,  // matches force_pe ACC_WIDTH output
    parameter ACC_WIDTH = 48
)(clk, resetn, enable, first, ax_in, ay_in, ax_sum, ay_sum);
    input wire clk, resetn, first, enable;

    input wire signed [DATA_WIDTH-1:0] ay_in, ax_in;
    output reg signed [ACC_WIDTH-1:0] ax_sum, ay_sum;

    always @(posedge clk) begin
        if(!resetn) begin
            ax_sum <= 0;
            ay_sum <= 0;
        end else if (enable && first) begin  // first terms - load without addition
            ax_sum <= ax_in;
            ay_sum <= ay_in;
        end else if(enable) begin
            ax_sum <= ax_sum + ax_in;
            ay_sum <= ay_sum + ay_in;
        end
    end
endmodule
