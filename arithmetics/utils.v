// fixed point multiplication
// x, y and mult share the same Q format: full product is computed first, then
// shifted back by FRAC_BITS and truncated to PRODUCT_WIDTH.
module fixed_mult #(
    parameter DATA_WIDTH  = 40,
    parameter FRAC_BITS  = 28,
    parameter PRODUCT_WIDTH = DATA_WIDTH
)(x, y, mult);
    input wire signed [DATA_WIDTH-1:0] x;
    input wire signed [DATA_WIDTH-1:0] y;

    output wire signed [PRODUCT_WIDTH-1:0] mult;

    // keep the full-width product so the shift happens before truncation
    wire signed [2*DATA_WIDTH-1:0] full = x * y;

    assign mult = full >>> FRAC_BITS;

endmodule


// read inverse lut instead - read from ROM
module inverse_distance_lut #(
    parameter ADDR_WIDTH = 10,
    parameter DATA_WIDTH = 40,
    parameter INIT_FILE = "inverse_distance.hex"
)(clk, enable, addr, value, valid);

    input  wire clk, enable;
    input  wire [ADDR_WIDTH-1:0] addr;

    output reg signed [DATA_WIDTH-1:0] value;
    output reg valid;

    reg [DATA_WIDTH-1:0] rom [0:(1<<ADDR_WIDTH)-1];

    initial $readmemh(INIT_FILE, rom);

    always @(posedge clk) begin
        if(enable) begin
            value <= rom[addr];
            valid <=1'b1;
        end else begin
            valid <= 1'b0;
        end
    end
endmodule
