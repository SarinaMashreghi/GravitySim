module lfsr_16b #(
    parameter [15:0] SEED = 16'hACE1 // non-zero seed
)(
    input  wire clk,
    input  wire resetn, 
    input  wire enable,
    output reg  [15:0] out
);
    // Feedback polynomial: x^16 + x^15 + x^13 + x^4 + 1
    wire feedback = out[15] ^ out[14] ^ out[12] ^ out[3];

    always @(posedge clk) begin
        if (!resetn) begin
            out <= SEED;
        end else if (enable) begin
            out <= {out[14:0], feedback};
        end
    end

endmodule