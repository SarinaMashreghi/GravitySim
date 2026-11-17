`timescale 1ns / 1ps

// object_display_multi draw FSM: IDLE -> ERASE -> DRAW -> IDLE
//   update 1: draw body 0 at (5,5) r=2 (red) and body 1 at (12,5) r=1 (blue)
//   update 2: body 0 moves to (6,8) -> erase both at old spots, draw at new ones
// A circle of r=2 is 13 pixels (5x5 box), r=1 is 5 pixels (3x3 box).
module testbench ( );

	parameter CLOCK_PERIOD = 10;

    reg CLOCK_50, resetn, update;
    reg [19:0] x, y, r; // {body1, body0}, 10 bits each
    reg [17:0] color;   // {body1, body0}, 9 bits each
    wire [7:0] VGA_R, VGA_G, VGA_B;
    wire VGA_HS, VGA_VS, VGA_BLANK_N, VGA_SYNC_N, VGA_CLK;

	initial begin
        CLOCK_50 <= 1'b0;
	end // initial

	always @ (*)
	begin : Clock_Generator
		#((CLOCK_PERIOD) / 2) CLOCK_50 <= ~CLOCK_50;
	end

	initial begin
        resetn <= 1'b0;
        #20 resetn <= 1'b1;
	end // initial

	initial begin
        update <= 0;
        x <= {10'd12, 10'd5};  
        y <= {10'd5, 10'd5};  
        r <= {10'd1, 10'd2};

        color <= {9'b000_000_111, 9'b111_000_000};   // body1 blue, body0 red

        #30 update <= 1;                             // frame 1
        #10 update <= 0;

        #500 x <= {10'd12, 10'd6}; y <= {10'd5, 10'd8};   // move body 0
        #10 update <= 1; // frame 2
        #10 update <= 0;
	end // initial

    // print state change with the number of pixels written in that phase
    integer writes = 0;
    reg [1:0] last_state = 0;
    always @(posedge CLOCK_50) begin
        #1;
        if (U1.state != last_state) begin // state change

            $display("%0d ns: %s -> %s  (%0d pixels written)", $time,
                     last_state == 0 ? "IDLE " : last_state == 1 ? "ERASE" : "DRAW ",
                     U1.state == 0 ? "IDLE " : U1.state == 1 ? "ERASE" : "DRAW ", writes);
            writes = 0;
            last_state = U1.state;
        end
        
        if (U1.write) 
            writes = writes + 1;
    end

	object_display_multi #(.N(2)) U1 (
        .CLOCK_50(CLOCK_50), .resetn(resetn), .update(update),
        .x(x), .y(y), .r(r), .color(color),
        .VGA_R(VGA_R), .VGA_G(VGA_G), .VGA_B(VGA_B),
        .VGA_HS(VGA_HS), .VGA_VS(VGA_VS), .VGA_BLANK_N(VGA_BLANK_N),
        .VGA_SYNC_N(VGA_SYNC_N), .VGA_CLK(VGA_CLK));

endmodule
