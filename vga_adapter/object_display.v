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
    reg write;
    wire color;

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

    always @(posedge CLOCK_50 or negedge resetn) begin
        if (!resetn) begin
            XC <= 0;
            YC <= 0;
            write <= 1'b0;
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

            write <= inside_circle &&
                    (px < 640) &&
                    (py < 480);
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