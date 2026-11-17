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
    resetn, update, x, y, r, color
);
    input wire CLOCK_50, resetn;
    input wire [N*COLOR_W-1:0] color;
    input wire [N*W-1:0] x, y, r;
    input wire update;

    output [7:0] VGA_R;
    output [7:0] VGA_G;
    output [7:0] VGA_B;

    output VGA_HS;
    output VGA_VS;
    output VGA_BLANK_N;
    output VGA_SYNC_N;
    output VGA_CLK;

    reg [W:0] XC, YC;

    localparam IW = (N > 1) ? $clog2(N) : 1; // index width for object counter
    localparam IDLE = 2'd0, ERASE = 2'd1, DRAW = 2'd2;

    reg [1:0] state;
    reg [IW-1:0] obj; // object counter
    reg [N*W-1:0] cur_x, cur_y, cur_r; // snapshot for this frame
    reg [N*COLOR_W-1:0] cur_color;
    reg [N*W-1:0] old_x, old_y, old_r; // last frame values for erasing 

    wire erasing = (state == ERASE);
    
    // part select with variable starting point
    wire [W-1:0] sx = erasing ? old_x[obj*W +: W] : cur_x[obj*W +: W];
    wire [W-1:0] sy = erasing ? old_y[obj*W +: W] : cur_y[obj*W +: W];
    wire [W-1:0] sr = erasing ? old_r[obj*W +: W] : cur_r[obj*W +: W];
    wire [COLOR_W-1:0] sc = erasing ? {COLOR_W{1'b0}} : cur_color[obj*COLOR_W +: COLOR_W]; // set color to black in erasing mode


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
            state <= IDLE;
            obj <= 0;
            XC <= 0;
            YC <= 0;
            cur_x <= 0; 
            cur_y <= 0; 
            cur_r <= 0;
            old_x <= 0; 
            old_y <= 0; 
            old_r <= 0;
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
                        state <= ERASE;
                        obj <= 0;
                    end
                default: begin // ERASE or DRAW: scan box of current body
                    if (XC != 2*sr) 
                        XC <= XC + 1'b1;
                    else begin
                        XC <= 0;
                        if (YC != 2*sr) 
                            YC <= YC + 1'b1;
                        else begin
                            YC <= 0;
                            if (obj != N-1) 
                                obj <= obj + 1'b1;
                            else begin
                                obj <= 0;
                                state <= erasing ? DRAW : IDLE;
                            end
                        end
                    end
                end
            endcase
        end
    end

    vga_adapter #(.BACKGROUND_IMAGE("UNUSED")) VGA (
        .resetn(resetn),
        .clock(CLOCK_50),
        .color(sc),
        .x(px[9:0]),
        .y(py[8:0]),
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