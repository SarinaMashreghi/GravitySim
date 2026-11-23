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
    localparam NUM_CONFIGS = 256; //originally 10 for the 10 randomized states in the old_hex files


    reg vsnow;
    reg vsprev;
    always @(posedge CLOCK_50) begin
        if (~KEY[0]) begin
            vsnow <= 1'b1;
            vsprev <= 1'b1;
        end else begin
            vsnow <= VGA_VS;
            vsprev <= vsnow;
        end 
    end
    wire tick = ~vsnow & vsprev;
    // this should fix the black bar my moving the update cycle to something that activates lowkey manually after cycle of travelling across the screen finishes

    // load the computed initial configurations from 
    reg [N*W-1:0] x_rom [0:NUM_CONFIGS-1], y_rom [0:NUM_CONFIGS-1], r_rom [0:NUM_CONFIGS-1];
    reg [N*COLOR_DEPTH-1:0] c_rom [0:NUM_CONFIGS-1];
    initial begin
        $readmemh("x.hex", x_rom);  
        $readmemh("y.hex", y_rom);
        $readmemh("r.hex", r_rom);  
        $readmemh("color.hex", c_rom);
    end

    // KEY[1]: next config (changed as according to next line)
// Step to the next frame every screen refresh (KEY[1] is now free, no using ROM)

//    reg [3:0] cfg;
    reg [7:0] cfg; //to see all 256 frames
    always @(posedge CLOCK_50) begin
        if (~KEY[0]) begin
            cfg <= 0;
        end else if (tick) begin
            cfg <= (cfg == NUM_CONFIGS-1) ? 4'd0 : cfg + 1'b1;
        end 
    end

    wire [N*W-1:0] x = x_rom[cfg];
    wire [N*W-1:0] y = y_rom[cfg];
    wire [N*W-1:0] r = r_rom[cfg];
    wire [N*9-1:0] color = c_rom[cfg];

    // ~60 Hz pulse for display
    // reg [19:0] tick_cnt; removing this 
    // wire tick = (tick_cnt == 20'd833_332); // 50e6 / 60 not sure if should be removed
    //always @(posedge CLOCK_50) begin
    //    if (~KEY[0])
    //        tick_cnt <= 20'd0;
    //    else
    //        tick_cnt <= tick ? 20'd0 : tick_cnt + 1'b1;
    //end // removing the hold condition should hopefully allow the object position to be updated once we can integrate dx dy with them from arithmetic

    assign LEDR = {2'b0, cfg}; // changing it from 6 zeroes to 2 zeroes because of reduced vacancy from expanding cfg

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