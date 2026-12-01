module top (CLOCK_50, VGA_R, VGA_G, VGA_B, KEY, SW, LEDR, VGA_HS,
        VGA_VS, VGA_BLANK_N, VGA_SYNC_N, VGA_CLK, PS2_CLK, PS2_DAT, HEX0, HEX1, HEX2, HEX3);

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
    output wire [6:0]  HEX0, HEX1, HEX2, HEX3;
    inout wire PS2_CLK, PS2_DAT; //inoutt for both ways having input and output

    wire [9:0] mouse_x, mouse_y;
    wire       left_click;

    parameter RESOLUTION = "640x480";
    parameter COLOR_DEPTH = 9;

    localparam N = 34;
    localparam W = 10;           // pixel coordinate width
    localparam DW = 40;          // fixed-point width, Q11.28
    localparam FRAC = 28;
    localparam NUM_CONFIGS = 10;
    localparam CFG_W = $clog2(NUM_CONFIGS); // SW[CFG_W:1] selects the config
    localparam CNT_W = $clog2(N+1);         // width of the active body count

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
    reg [CNT_W-1:0]         n_rom [0:NUM_CONFIGS-1];  // number of bodies of each config

    // config files of this N: config/n<N>/ (made by sw/gen_configs.py N), change the 8 paths with N
    initial begin
        $readmemh("config/n34/x.hex", x_rom);
        $readmemh("config/n34/y.hex", y_rom);
        $readmemh("config/n34/vx.hex", vx_rom);
        $readmemh("config/n34/vy.hex", vy_rom);
        $readmemh("config/n34/gm.hex", gm_rom);
        $readmemh("config/n34/r.hex", r_rom);
        $readmemh("config/n34/color.hex", c_rom);
        $readmemh("config/n34/count.hex", n_rom);
    end

    wire resetn = KEY[0];

    // Switches:
    //   SW[0]    pause (up = physics stopped, screen and mouse keep working)
    //   SW[4:1]  config, loaded at reset
    //   SW[5]    up = trails off
    //   SW[6]    up = time runs backwards
    //   SW[9:8]  type of the body added by a mouse click
    //   KEY[1]:  paused -> one physics step, running -> remove the last body

    reg paused, rev, trails_off;
    always @(posedge CLOCK_50) begin
        paused <= SW[0];
        rev <= SW[6];
        trails_off <= SW[5];
    end

    // config select
    wire [CFG_W-1:0] sw_cfg = SW[CFG_W:1];
    wire [CFG_W-1:0] cfg = (sw_cfg < NUM_CONFIGS) ? sw_cfg : {CFG_W{1'b0}};
    wire [CNT_W-1:0] n_cfg = n_rom[cfg];

    reg signed [N*DW-1:0] x, y, vx, vy, gm;
    reg [N*W-1:0] r;
    reg [N*COLOR_DEPTH-1:0] color;
    reg [CNT_W-1:0] n_cnt;      // bodies in use: slots 0..n_cnt-1 are simulated and drawn

    wire signed [N*DW-1:0] x_next, y_next, vx_next, vy_next;
    wire valid_out;

    // screen edge bounce
    wire signed [N*DW-1:0] x_bnd, y_bnd, vx_bnd, vy_bnd;
    reg rev_step;       // direction of time of the running step
    wire core_start;
    always @(posedge CLOCK_50)
        if (core_start) rev_step <= rev;
    wall_bounce #(.N(N), .DATA_WIDTH(DW), .FRAC_BITS(FRAC), .W(W)) u_walls (
        .r(r), .rev(rev_step),
        .x_in(x_next), .y_in(y_next), .vx_in(vx_next), .vy_in(vy_next),
        .x_out(x_bnd), .y_out(y_bnd), .vx_out(vx_bnd), .vy_out(vy_bnd)
    );

    // time step control: KEY[3] doubles dt, KEY[2] halves it
    // dt = DT_MIN << dt_lvl: 0.02, 0.04, 0.08, 0.16, 0.32 (default), 0.64, 1.28
    localparam DT_LVL_INIT = 4;
    localparam DT_LVL_MAX = 6;
    localparam signed [DW-1:0] DT_MIN = 5368709;  // 0.02 in Q11.28

    // key edge detector
    reg k1_q, k2_q, k3_q;
    always @(posedge CLOCK_50) begin
        k1_q <= KEY[1];
        k2_q <= KEY[2];
        k3_q <= KEY[3];
    end

    wire key1 = k1_q & ~KEY[1];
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
    wire signed [DW-1:0] dt_fwd = DT_MIN <<< dt_lvl;
    wire signed [DW-1:0] dt = rev ? -dt_fwd : dt_fwd;
    
    // Latch click until nbody_core finishes its current step
    reg spawn_list;
    reg [9:0] spawn_x, spawn_y;
    wire full = (n_cnt == N);   // all slots used: new spawn requests are ignored, nothing is overwritten
    wire [$clog2(N)-1:0] spawn_objects = n_cnt[$clog2(N)-1:0]; // body slot of the next spawn = first free slot
    
    // while paused no step finishes, so the spawn is written on the next frame tick instead
    wire spawn_go = spawn_list && (valid_out || (paused && tick));
    wire step = key1 && paused;
    assign core_start = (tick && !paused) || step;                                     // one physics step while paused
    wire remove = key1 && !paused && n_cnt > 1 && !(spawn_go && !full);   // drop the last body

    always @(posedge CLOCK_50) begin
        if(!resetn) begin
            x <= x_rom[cfg];
            y <= y_rom[cfg];
            vx <= vx_rom[cfg];
            vy <= vy_rom[cfg];
            gm <= gm_rom[cfg];
            r <= r_rom[cfg];
            color <= c_rom[cfg];
            n_cnt <= n_cfg;
        end else begin
            if (valid_out) begin
                x <= x_bnd;
                y <= y_bnd;
                vx <= vx_bnd;
                vy <= vy_bnd;
            end

            if (spawn_go && !full) begin
                n_cnt <= n_cnt + 1'b1;
                x[spawn_objects*DW +: DW] <= {2'b00, spawn_x, {FRAC{1'b0}}};
                y[spawn_objects*DW +: DW] <= {2'b00, spawn_y, {FRAC{1'b0}}};
                vx[spawn_objects*DW +: DW] <= {DW{1'b0}}; // start stationary
                vy[spawn_objects*DW +: DW] <= {DW{1'b0}};
                case (SW[9:8])
                    2'b00: begin // Asteroid
                        gm[spawn_objects*DW +: DW] <= 40'd2684354560;
                        r[spawn_objects*W +: W] <= 10'd4;
                        color[spawn_objects*COLOR_DEPTH +: COLOR_DEPTH] <= 9'b100_100_100;
                    end
                    2'b01: begin // Planet
                        gm[spawn_objects*DW +: DW] <= 40'd26843545600;
                        r[spawn_objects*W +: W] <= 10'd8;
                        color[spawn_objects*COLOR_DEPTH +: COLOR_DEPTH] <= 9'b000_111_111;
                    end
                    2'b10: begin // Star
                        gm[spawn_objects*DW +: DW] <= 40'd134217728000;
                        r[spawn_objects*W +: W] <= 10'd12;
                        color[spawn_objects*COLOR_DEPTH +: COLOR_DEPTH] <= 9'b111_111_000;
                    end
                    2'b11: begin // Blackhole
                        gm[spawn_objects*DW +: DW] <= 40'd402653184000;
                        r[spawn_objects*W +: W] <= 10'd6;
                        color[spawn_objects*COLOR_DEPTH +: COLOR_DEPTH] <= 9'b111_000_111;
                    end
                endcase
            end
        else if (remove) n_cnt <= n_cnt - 1'b1;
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
        end else begin
            if (spawn_go) begin
                spawn_list <= 1'b0;
            end
            // a new request wins over the clear above if both happen in one cycle
            if (left_click) begin
                spawn_list <= 1'b1;
                spawn_x <= mouse_x;
                spawn_y <= mouse_y;
            end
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
        .valid_in(core_start),   // no tick = no new step = physics paused
        .valid_out(valid_out),
        .n_active(n_cnt)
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

    // HEX1-0 = number of bodies, HEX3 = dt level
    function [6:0] seg7(input [3:0] d);
        case (d)
            4'd0: seg7 = 7'b1000000;
            4'd1: seg7 = 7'b1111001;
            4'd2: seg7 = 7'b0100100;
            4'd3: seg7 = 7'b0110000;
            4'd4: seg7 = 7'b0011001;
            4'd5: seg7 = 7'b0010010;
            4'd6: seg7 = 7'b0000010;
            4'd7: seg7 = 7'b1111000;
            4'd8: seg7 = 7'b0000000;
            default: seg7 = 7'b0010000;
        endcase
    endfunction

    wire [3:0] cnt_tens = (n_cnt >= 60) ? 4'd6 : (n_cnt >= 50) ? 4'd5 : (n_cnt >= 40) ? 4'd4 :
                          (n_cnt >= 30) ? 4'd3 : (n_cnt >= 20) ? 4'd2 : (n_cnt >= 10) ? 4'd1 : 4'd0;
    wire [3:0] cnt_ones = n_cnt - cnt_tens * 4'd10;
    assign HEX0 = seg7(cnt_ones);
    assign HEX1 = (cnt_tens == 0) ? 7'h7F : seg7(cnt_tens);
    assign HEX2 = 7'h7F;
    assign HEX3 = seg7({1'b0, dt_lvl});

    // LEDR[9:7] = dt level, LEDR[6] = paused, LEDR[5] = spawn waiting to be written, LEDR[CFG_W-1:0] = selected config
    assign LEDR = {dt_lvl, paused, spawn_list, 1'b0, {(4-CFG_W){1'b0}}, cfg};

    object_display_multi #(.N(N), .W(W)) u_display (
        .CLOCK_50(CLOCK_50),
        .resetn(resetn),
        .update(tick),
        .mouse_x(mouse_x),
        .mouse_y(mouse_y),
        .n_active(n_cnt),
        .trails(!trails_off),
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