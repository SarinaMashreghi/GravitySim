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
    output wire [9:0]  LEDR;

    parameter RESOLUTION = "640x480";
    parameter COLOR_DEPTH = 9; 

    localparam N = 8;
    localparam W = 10;
    localparam NUM_CONFIGS = 10;

    // load the computed initial configurations from 
    reg [N*W-1:0] x_rom [0:NUM_CONFIGS-1], y_rom [0:NUM_CONFIGS-1], r_rom [0:NUM_CONFIGS-1];
    reg [N*COLOR_DEPTH-1:0] c_rom [0:NUM_CONFIGS-1];
    initial begin
        $readmemh("x.hex", x_rom);  
        $readmemh("y.hex", y_rom);
        $readmemh("r.hex", r_rom);  
        $readmemh("color.hex", c_rom);
    end

    // KEY[1]: next config
    reg [3:0] cfg;
    reg held;
    always @(posedge CLOCK_50) begin
        if (~KEY[0]) begin
            cfg <= 0; held <= 0;
        end else if (~KEY[1] && !held) begin
            held <= 1;
            cfg <= (cfg == NUM_CONFIGS-1) ? 4'd0 : cfg + 1'b1;
        end else if (KEY[1])
            held <= 0;
    end

    wire [N*W-1:0] x = x_rom[cfg];
    wire [N*W-1:0] y = y_rom[cfg];
    wire [N*W-1:0] r = r_rom[cfg];
    wire [N*9-1:0] color = c_rom[cfg];

    // ~60 Hz pulse for display
    reg [19:0] tick_cnt;
    wire tick = (tick_cnt == 20'd833_332); // 50e6 / 60
    always @(posedge CLOCK_50) begin
        if (~KEY[0])
            tick_cnt <= 20'd0;
        else
            tick_cnt <= tick ? 20'd0 : tick_cnt + 1'b1;
    end

    assign LEDR = {6'b0, cfg};

    object_display_multi #(.N(N), .W(W)) U1 (
        .CLOCK_50(CLOCK_50),
        .resetn(KEY[0]),
        .update(tick),
        .x(x), .y(y), .r(r), .color(color),
        .VGA_R(VGA_R), .VGA_G(VGA_G), .VGA_B(VGA_B),
        .VGA_HS(VGA_HS), .VGA_VS(VGA_VS),
        .VGA_BLANK_N(VGA_BLANK_N), .VGA_SYNC_N(VGA_SYNC_N),
        .VGA_CLK(VGA_CLK)
    );

endmodule