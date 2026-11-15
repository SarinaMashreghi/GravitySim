module object_display #(
    parameter N = 4, // number of objects
    parameter PIXEL_ADDR_WIDTH = 10
) (
    x, y, r
); 
    input wire [PIXEL_ADDR_WIDTH-1:0] x[0:N-1];
    input wire [PIXEL_ADDR_WIDTH-1:0] y[0:N-1];
    input wire [PIXEL_ADDR_WIDTH-1:0] r[0:N-1];

    
endmodule