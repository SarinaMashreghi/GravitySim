module object_display #(
    parameter PIXEL_ADDR_WIDTH = 10
) (
    CLOCK_50, VGA_R, VGA_G, VGA_B,
    VGA_HS, VGA_VS, VGA_BLANK_N, VGA_SYNC_N, VGA_CLK,
    resetn, x, y, r
);
    input wire [PIXEL_ADDR_WIDTH-1:0] x, y, r;
    input wire CLOCK_50, resetn;
    output [7:0] VGA_R;
    output [7:0] VGA_G;
    output [7:0] VGA_B;
    output VGA_HS;
    output VGA_VS;
    output VGA_BLANK_N;
    output VGA_SYNC_N;
    output VGA_CLK;

    reg [PIXEL_ADDR_WIDTH-1:0] XC, YC;
    wire write;
    wire [8:0] color;

    assign color = {9{1'b1}};

    wire signed [12:0] dx, dy;
    wire signed [25:0] dx2, dy2;
    wire [25:0] dist2;
    wire inside_circle;
    wire [PIXEL_ADDR_WIDTH-1:0] px, py;

    assign px = x + XC - r;
    assign py = y + YC - r;
    assign dx = px - x;
    assign dy = py - y;
    assign dx2 = dx * dx;
    assign dy2 = dy * dy;
    assign dist2 = dx2 + dy2;
    assign inside_circle = (dist2 <= (r * r));

    assign write = inside_circle && (px < 640) && (py < 480);

    always @(posedge CLOCK_50 or negedge resetn) begin
        if (!resetn) begin
            XC <= 0;
            YC <= 0;
        end else begin
            if (XC == (2*r)) begin
                XC <= 0;
                if (YC == (2*r))
                    YC <= 0;
                else
                    YC <= YC + 1'b1;
            end else begin
                XC <= XC + 1'b1;
            end

        end
    end

    vga_adapter VGA (
        .resetn(resetn),
        .clock(CLOCK_50),
        .color(color),
        .x(px),
        .y(py),
        .write(write),
        .VGA_R(VGA_R),
        .VGA_G(VGA_G),
        .VGA_B(VGA_B),
        .VGA_HS(VGA_HS),
        .VGA_VS(VGA_VS),
        .VGA_BLANK_N(VGA_BLANK_N),
        .VGA_SYNC_N(VGA_SYNC_N),
        .VGA_CLK(VGA_CLK)
    );

endmodule

module object_display_multi #(
    parameter N = 4, // number of bodies
    parameter W = 10, // pixel address width
    parameter COLS = 640,
    parameter ROWS = 480, 
    parameter COLOR_W = 9 
) (
    CLOCK_50, VGA_R, VGA_G, VGA_B,
    VGA_HS, VGA_VS, VGA_BLANK_N, VGA_SYNC_N, VGA_CLK,
    resetn, update, x, y, r, color, mouse_x, mouse_y, n_active, trails
);
    input wire CLOCK_50, resetn;
    input wire [N*COLOR_W-1:0] color;
    input wire [N*W-1:0] x, y, r;
    input wire update;
    input wire [$clog2(N+1)-1:0] n_active; // number of bodies in use (slots 0..n_active-1)
    input wire trails; // 0 = trails are erased instead of drawn

    output [7:0] VGA_R;
    output [7:0] VGA_G;
    output [7:0] VGA_B;

    output VGA_HS;
    output VGA_VS;
    output VGA_BLANK_N;
    output VGA_SYNC_N;
    output VGA_CLK;

    reg [W:0] XC, YC;

    //for mouse
    input wire [W-1:0] mouse_x, mouse_y;
    reg [W-1:0] cur_mx, cur_my, old_mx, old_my;
    reg [2:0] cur_pixel; //for counting 0 to 4 when drawing crosshair cross (+)

    localparam IW = (N > 1) ? $clog2(N) : 1; // index width for object counter
    localparam IDLE = 3'd0, ERASE_TRAIL = 3'd1, ERASE = 3'd2, DRAW_TRAIL = 3'd3, DRAW = 3'd4, ERASE_CUR = 3'd5, DRAW_CUR = 3'd6, CLEAR = 3'd7;
    localparam BITS_TRAIL = 5;
    localparam LEN_TRAIL = 32;

    reg [2:0] state; // IDLE -> ERASE_TAIL -> ERASE -> ERASE_CUR -> DRAW_TRAIL -> DRAW -> DRAW_CUR -> IDLE
    reg [IW-1:0] obj; // object counter
    reg [N*W-1:0] cur_x, cur_y, cur_r; // screenshot for this frame
    reg [N*COLOR_W-1:0] cur_color;
    reg [$clog2(N+1)-1:0] cur_n, old_n; // n_active of this frame / of the previous frame (what is on screen)
    reg [N*W-1:0] old_x, old_y, old_r; // previous frame values for erasing 
    reg [N*W-1:0] trail_x [0:LEN_TRAIL-1];
    reg [N*W-1:0] trail_y [0:LEN_TRAIL-1];
    reg [N-1:0]   trail_v [0:LEN_TRAIL-1]; // body had a real position when the slot was recorded
    integer ti;
    reg [BITS_TRAIL-1:0] oldslots;// for deleting the oldest one stored in trail x and y once per cycle
    //should add 1 and then round from 31 to 0 and add new old point to recorded slots
    reg [BITS_TRAIL-1:0] drawslots; // draws the trail points stored in the slots

    wire erasing = (state == ERASE);
    wire [$clog2(N+1)-1:0] nlast = (erasing ? old_n : cur_n) - 1'b1; // last body to visit
    wire [N-1:0] act_mask = {N{1'b1}} >> (N - cur_n); // bit k set for k < cur_n
    
    // part select with variable starting point
    wire [W-1:0] sx = erasing ? old_x[obj*W +: W] : cur_x[obj*W +: W];
    wire [W-1:0] sy = erasing ? old_y[obj*W +: W] : cur_y[obj*W +: W];
    wire [W-1:0] sr = erasing ? old_r[obj*W +: W] : cur_r[obj*W +: W];
    //wire [COLOR_W-1:0] sc = erasing ? {COLOR_W{1'b0}} : cur_color[obj*COLOR_W +: COLOR_W]; // set color to black in erasing mode
    wire center = (XC == sr && YC == sr);
    wire [COLOR_W-1:0] sc = (erasing && !center) ? {COLOR_W{1'b0}} : cur_color[obj*COLOR_W +: COLOR_W]; // mux !
    //now this should leave a trail as the center stays behind because of not center
    // NOTE : If running into problems, maybe delete the !center condition and see how it goes?

    wire signed [W+1:0] dx = $signed({1'b0, XC}) - $signed({2'b0, sr}); // convert unsigned to positive signed
    wire signed [W+1:0] dy = $signed({1'b0, YC}) - $signed({2'b0, sr});
    wire signed [W+1:0] px = $signed({2'b0, sx}) + dx;
    wire signed [W+1:0] py = $signed({2'b0, sy}) + dy;

    wire [2*W+3:0] dist2 = dx*dx + dy*dy; // width: 2*(W+2)-1
    wire [2*W-1:0] r2 = sr*sr;
    wire inside = dist2 <= r2;

    wire on_screen = px >= 0 && px < COLS && py >= 0 && py < ROWS;
    wire write = (state != IDLE) && inside && on_screen;

    always @(posedge CLOCK_50) begin
        if(!resetn) begin
            state <= CLEAR; // wipe the old picture (the frame buffer is not cleared by reset)
            obj <= 0;
            XC <= 0;
            YC <= 0;
            old_x <= 0; 
            old_y <= 0; 
            old_r <= 0;
            cur_n <= 0;
            old_n <= 0; // nothing on screen yet
            cur_x <= 0;
            cur_y <= 0;
            cur_r <= 0;
            cur_color <= 0;
            for (ti = 0; ti < LEN_TRAIL; ti = ti + 1)
                trail_v[ti] <= 0;
            oldslots <= 0;
            drawslots <= 0;
            cur_pixel <= 0;
            cur_mx <= 320;
            old_mx <= 320;
            cur_my <= 240;
            old_my <= 240;
        end else begin
            case (state)
                IDLE:
                    if(update) begin
                        old_x <= cur_x;
                        old_y <= cur_y;
                        old_r <= cur_r;
                        cur_x <= x;
                        cur_y <= y;
                        cur_r <= r;
                        cur_color <= color;
                        old_n <= cur_n;
                        cur_n <= (n_active == 0) ? 1 : n_active; // 0 bodies would break the loops
                        state <= ERASE_TRAIL;
                        obj <= 0;
                        old_mx <= cur_mx;
                        old_my <= cur_my;
                        cur_mx <= mouse_x;
                        cur_my <= mouse_y;                        
                    end

                ERASE_TRAIL: begin
                    if (obj == N-1) begin //Ring Buffer wrap around over here
                        trail_x[oldslots] <= cur_x;
                        trail_y[oldslots] <= cur_y;
                        trail_v[oldslots] <= act_mask;
                        oldslots <= oldslots + 1'b1;
                        obj <= 0;
                        state <= (old_n == 0) ? ERASE_CUR : ERASE; // nothing to erase right after a wipe
                    end else begin
                        obj <= obj + 1'b1;
                    end
                end

                DRAW_TRAIL: begin
                    if (obj == N-1) begin 
                        obj <= 0;
                        if (drawslots == LEN_TRAIL - 1) begin
                            drawslots <= 0;
                            state <= DRAW;
                        end else begin
                            drawslots <= drawslots + 1'b1;
                        end
                    end else begin
                        obj <= obj + 1'b1;
                    end
                end

                CLEAR: begin // write black over the whole screen, 640 x 480 cycles
                    if (XC == COLS-1) begin
                        XC <= 0;
                        if (YC == ROWS-1) begin
                            YC <= 0;
                            state <= IDLE;
                        end else
                            YC <= YC + 1'b1;
                    end else
                        XC <= XC + 1'b1;
                end

                ERASE_CUR: begin
                    if (cur_pixel== 3'd4) begin
                        cur_pixel<= 0;
                        state <= DRAW_TRAIL;
                    end else begin
                        cur_pixel <= cur_pixel + 1'd1;
                    end
                end

                DRAW_CUR: begin
                    if (cur_pixel== 3'd4) begin
                        cur_pixel<= 0;
                        state <= IDLE;
                    end else begin
                        cur_pixel <= cur_pixel + 1'd1;
                    end
                end

                default: begin 
                    if (XC != 2*sr) 
                        XC <= XC + 1'b1;
                    else begin
                        XC <= 0;
                        if (YC != 2*sr) 
                            YC <= YC + 1'b1;
                        else begin
                            YC <= 0;
                            if (obj != nlast) 
                                obj <= obj + 1'b1;
                            else begin
                                obj <= 0;
                                drawslots <= 0;
                                //state <= erasing ? DRAW_TRAIL : IDLE;
                                cur_pixel<= 0;
                                state <= erasing ? ERASE_CUR : DRAW_CUR;
                            end
                        end
                    end
                end
            endcase
        end
    end

    wire is_trail = (state == ERASE_TRAIL) || (state == DRAW_TRAIL);
    wire [BITS_TRAIL-1:0] slot = (state == ERASE_TRAIL) ? oldslots : drawslots; 
    wire [W-1:0] tx = trail_x[slot][obj*W +: W];
    wire [W-1:0] ty = trail_y[slot][obj*W +: W];
    wire trail_onscreen = trail_v[slot][obj] && (tx < COLS) && (ty < ROWS);
    //This above is selecting Trail pixel, 1 pixel per object

   //This below is all mouse cursor and rodent stuff
    wire is_cur = (state == ERASE_CUR) || (state == DRAW_CUR);
    wire [W-1:0] cmx = (state == ERASE_CUR) ? old_mx : cur_mx;
    wire [W-1:0] cmy = (state == ERASE_CUR) ? old_my : cur_my;
    wire [W-1:0] cx = (cur_pixel == 3'd1) ? cmx - 10'd1 : (cur_pixel == 3'd2) ? cmx + 10'd1 : cmx;
    wire [W-1:0] cy = (cur_pixel == 3'd3) ? cmy - 10'd1 : (cur_pixel == 3'd4) ? cmy + 10'd1 : cmy;
    wire makesureitsonscreen = (cx < COLS) && (cy < ROWS);


    //This below is the final MUX I am putting after all these wires above to show what goes into the VGA adapter
    wire is_clear = (state == CLEAR);
    wire [W-1:0] vga_x = is_clear ? XC[W-1:0] : is_cur ? cx : is_trail ? tx : px[W-1:0];
    wire [W-1:0] vga_y = is_clear ? YC[W-1:0] : is_cur ? cy : is_trail ? ty : py[W-1:0];
    wire [COLOR_W-1:0] vga_color = (state == ERASE_TRAIL || state == ERASE_CUR || is_clear || (state == DRAW_TRAIL && !(trails && obj < cur_n))) ? {COLOR_W{1'b0}} : (state == DRAW_CUR) ? {COLOR_W{1'b1}} : sc;
    wire vga_write = is_clear ? 1'b1 : is_cur ? makesureitsonscreen : is_trail ? trail_onscreen : write;

    vga_adapter #(.BACKGROUND_IMAGE("UNUSED")) VGA (
        .resetn(resetn),
        .clock(CLOCK_50),
        .color(vga_color),
        .x(vga_x[9:0]),
        .y(vga_y[8:0]),
        .write(vga_write),
        .VGA_R(VGA_R),
        .VGA_G(VGA_G),
        .VGA_B(VGA_B),
        .VGA_HS(VGA_HS),
        .VGA_VS(VGA_VS),
        .VGA_BLANK_N(VGA_BLANK_N),
        .VGA_SYNC_N(VGA_SYNC_N),
        .VGA_CLK(VGA_CLK)
    );

endmodule