module top (CLOCK_50, VGA_R, VGA_G, VGA_B, KEY, SW, LEDR,
			VGA_HS, VGA_VS, VGA_BLANK_N, VGA_SYNC_N, VGA_CLK);

    input  wire [3:0]     KEY;
    input  wire [9:0]     SW;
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
    localparam W = 10;           // pixel coordinate width
    localparam DW = 40;          // fixed-point width, Q11.28
    localparam FRAC = 28;
    localparam NUM_CONFIGS = 10;
    localparam CFG_W = $clog2(NUM_CONFIGS); // SW[CFG_W-1:0] selects the config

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
    wire tick = ~vsnow & vsprev;   // 1 cycle per frame, starts one physics step

    reg [N*DW-1:0] x_rom  [0:NUM_CONFIGS-1],
                   y_rom  [0:NUM_CONFIGS-1],
                   vx_rom [0:NUM_CONFIGS-1],
                   vy_rom [0:NUM_CONFIGS-1],
                   gm_rom [0:NUM_CONFIGS-1];  // G * mass calculated in sw script
    reg [N*W-1:0]           r_rom [0:NUM_CONFIGS-1];
    reg [N*COLOR_DEPTH-1:0] c_rom [0:NUM_CONFIGS-1];

    initial begin
        $readmemh("config/init/x.hex", x_rom);
        $readmemh("config/init/y.hex", y_rom);
        $readmemh("config/init/vx.hex", vx_rom);
        $readmemh("config/init/vy.hex", vy_rom);
        $readmemh("config/init/gm.hex", gm_rom);
        $readmemh("config/init/r.hex", r_rom);
        $readmemh("config/init/color.hex", c_rom);
    end

    wire resetn = KEY[0];

    // config select: the switches pick the config that is loaded at reset
    wire [CFG_W-1:0] sw_cfg = SW[CFG_W-1:0];
    wire [CFG_W-1:0] cfg = (sw_cfg < NUM_CONFIGS) ? sw_cfg : {CFG_W{1'b0}};

    reg signed [N*DW-1:0] x, y, vx, vy, gm;
    reg [N*W-1:0] r;
    reg [N*COLOR_DEPTH-1:0] color;

    wire signed [N*DW-1:0] x_next, y_next, vx_next, vy_next;
    wire valid_out;

    // time step control: KEY[3] doubles dt, KEY[2] halves it
    // dt = DT_MIN << dt_lvl: 0.02, 0.04, 0.08, 0.16, 0.32 (default), 0.64, 1.28
    localparam DT_LVL_INIT = 4;
    localparam DT_LVL_MAX = 6;
    localparam signed [DW-1:0] DT_MIN = 5368709;  // 0.02 in Q11.28

    // key edge detector
    reg k2_q, k3_q;
    always @(posedge CLOCK_50) begin
        k2_q <= KEY[2];
        k3_q <= KEY[3];
    end

    wire dt_dec = k2_q & ~KEY[2];   // falling edge = press
    wire dt_inc = k3_q & ~KEY[3];

    reg [2:0] dt_lvl;
    always @(posedge CLOCK_50) begin
        if (!resetn)
            dt_lvl <= DT_LVL_INIT;
        else if (dt_inc && dt_lvl < DT_LVL_MAX)
            dt_lvl <= dt_lvl + 1'b1;
        else if (dt_dec && dt_lvl > 0)
            dt_lvl <= dt_lvl - 1'b1;
    end
    wire signed [DW-1:0] dt = DT_MIN <<< dt_lvl;

    always @(posedge CLOCK_50) begin
        if(!resetn) begin
            x <= x_rom[cfg];
            y <= y_rom[cfg];
            vx <= vx_rom[cfg];
            vy <= vy_rom[cfg];
            gm <= gm_rom[cfg];
            r <= r_rom[cfg];
            color <= c_rom[cfg];
        end else if (valid_out) begin
            x <= x_next;
            y <= y_next;
            vx <= vx_next;
            vy <= vy_next;
        end
    end

    nbody_core #(.N(N), .DATA_WIDTH(DW), .FRAC_BITS(FRAC)) u_nbody (
        .clk(CLOCK_50),
        .resetn(resetn),
        .x(x),
        .y(y),
        .gm(gm),
        .vx(vx),
        .vy(vy),
        .dt(dt),
        .x_next(x_next),
        .y_next(y_next),
        .vx_next(vx_next),
        .vy_next(vy_next),
        .valid_in(tick),
        .valid_out(valid_out)
    );

    // Q11.28 -> pixel coordinates, clamped to the screen
    wire [N*W-1:0] x_px, y_px;
    genvar g;
    generate
        for (g = 0; g < N; g = g + 1) begin: px_conv
            wire signed [DW-FRAC-1:0] xi = x[g*DW + FRAC +: DW-FRAC]; // integer part
            wire signed [DW-FRAC-1:0] yi = y[g*DW + FRAC +: DW-FRAC];
            assign x_px[g*W +: W] = (xi < 0) ? {W{1'b0}} : (xi > 639) ? 10'd639 : xi[W-1:0];
            assign y_px[g*W +: W] = (yi < 0) ? {W{1'b0}} : (yi > 479) ? 10'd479 : yi[W-1:0];
        end
    endgenerate

    // LEDR[6:0] = selected config, LEDR[9:7] = dt level (needs CFG_W <= 7)
    assign LEDR = {dt_lvl, {(7-CFG_W){1'b0}}, cfg};

    object_display_multi #(.N(N), .W(W)) u_display (
        .CLOCK_50(CLOCK_50),
        .resetn(resetn),
        .update(tick),
        .x(x_px),
        .y(y_px),
        .r(r),
        .color(color),
        .VGA_R(VGA_R), .VGA_G(VGA_G), .VGA_B(VGA_B),
        .VGA_HS(VGA_HS), .VGA_VS(VGA_VS),
        .VGA_BLANK_N(VGA_BLANK_N), .VGA_SYNC_N(VGA_SYNC_N),
        .VGA_CLK(VGA_CLK)
    );

endmodule