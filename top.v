module top (CLOCK_50, VGA_R, VGA_G, VGA_B, KEY, LEDR,
			VGA_HS, VGA_VS, VGA_BLANK_N, VGA_SYNC_N, VGA_CLK);

    input  wire [3:0]     KEY;
    input CLOCK_50;             // DE-series 50 MHz clock signal
    output wire [7:0]  VGA_R;
    output wire [7:0]  VGA_G;
    output wire [7:0]  VGA_B;
    output wire        VGA_HS;
    output wire        VGA_VS;
    output wire        VGA_CLK;
    output wire        VGA_BLANK_N;
    output wire        VGA_SYNC_N;
    output wire [9:10] LEDR;

    // The VGA resolution, which can be set to "640x480", "320x240", or "160x120"
    parameter RESOLUTION = "640x480";
    parameter COLOR_DEPTH = 9; // Can be set to 9, 6, or 3
    // VGA x bitwidth
    parameter n = (RESOLUTION == "640x480") ? 10 : ((RESOLUTION == "320x240") ? 9 : 8);
    wire [9:0] x = 10'd320;
    wire [9:0] y = 10'd240;
    wire [9:0] r = 10'd10;

    assign LEDR = {9'b0, 1'b1};

    object_display U1 (
        .CLOCK_50(CLOCK_50),
        .VGA_R(VGA_R),
        .VGA_G(VGA_G),
        .VGA_B(VGA_B),
        .VGA_HS(VGA_HS),
        .VGA_VS(VGA_VS),
        .VGA_BLANK_N(VGA_BLANK_N),
        .VGA_SYNC_N(VGA_SYNC_N),
        .VGA_CLK(VGA_CLK),
        .resetn(KEY[0]),
        .x(x),
        .y(y),
        .r(r)
    );

endmodule