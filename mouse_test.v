module mouse_test_top (CLOCK_50, VGA_R, VGA_G, VGA_B, KEY, SW, LEDR, VGA_HS,
        VGA_VS, VGA_BLANK_N, VGA_SYNC_N, VGA_CLK, PS2_CLK, PS2_DAT);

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
    inout wire PS2_CLK, PS2_DAT; //inoutt for both ways having input and output

    wire [9:0] mouse_x, mouse_y;
    wire       left_click;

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
    end //this whole thing handles the updating , falling edge detector 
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
    
    // Latch click until nbody_core finishes its current step
    reg spawn_list;
    reg [9:0] spawn_x, spawn_y;
    reg [2:0] spawn_objects; // cycles through body slots 0..7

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

            if (spawn_list) begin
        x[spawn_objectsDW +: DW] <= {2'b00, spawn_x, {FRAC{1'b0}}};
        y[spawn_objectsDW +: DW] <= {2'b00, spawn_y, {FRAC{1'b0}}};
        vx[spawn_objectsDW +: DW] <= {DW{1'b0}}; // start stationary
        vy[spawn_objectsDW +: DW] <= {DW{1'b0}};
        case (SW[9:8])
        2'b00: begin // Asteroid
        gm[spawn_objectsDW +: DW] <= 40'd2684354560;
        r[spawn_objectsW +: W] <= 10'd4;
        color[spawn_objectsCOLOR_DEPTH +: COLOR_DEPTH] <= 9'b100_100_100;
        end
        2'b01: begin // Planet
        gm[spawn_objectsDW +: DW] <= 40'd26843545600;
        r[spawn_objectsW +: W] <= 10'd8;
        color[spawn_objectsCOLOR_DEPTH +: COLOR_DEPTH] <= 9'b000_111_111;
        end
        2'b10: begin // Star
        gm[spawn_objectsDW +: DW] <= 40'd134217728000;
        r[spawn_objectsW +: W] <= 10'd12;
        color[spawn_objectsCOLOR_DEPTH +: COLOR_DEPTH] <= 9'b111_111_000;
        end
        2'b11: begin // Blackhole
        gm[spawn_objectsDW +: DW] <= 40'd402653184000;
        r[spawn_objectsW +: W] <= 10'd6;
        color[spawn_objectsCOLOR_DEPTH +: COLOR_DEPTH] <= 9'b111_000_111;
        end
        endcase
        end
    end
    end

    ps2_mouse u_mouse (
        .clk(CLOCK_50),
        .resetn(resetn),
        .PS2_CLK(PS2_CLK),
        .PS2_DAT(PS2_DAT),
        .mouse_x(mouse_x),
        .mouse_y(mouse_y),
        .leftclick(left_click)
    );

    always @(posedge CLOCK_50) begin
        if (!resetn) begin
            spawn_list <= 1'b0;
            spawn_objects <= 3'd0;
        end else if (left_click) begin
            spawn_list <= 1'b1;
            spawn_x <= mouse_x;
            spawn_y <= mouse_y;
        end else if (valid_out && spawn_list) begin
            spawn_list <= 1'b0;
            spawn_objects <= spawn_objects + 3'd1;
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
        .valid_out(valid_out),
        .n_active(N)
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
        .mouse_x(mouse_x),
        .mouse_y(mouse_y),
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