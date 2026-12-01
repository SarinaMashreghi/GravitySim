module ps2_mouse (
    input  wire clk,
    input  wire resetn,     
    inout  wire PS2_CLK,
    inout  wire PS2_DAT,
    output reg [9:0] mouse_x,     
    output reg [9:0] mouse_y,     
    output wire leftclick   
);

wire [7:0] rx_data; //8bit command that came from mouse
wire rx_en; // pulses when a byte comes to rx_data
wire cmd_sent;
wire cmd_err; //for command
reg [7:0] tx_cmd; // what we send to the command
reg tx_send; //for sending the 8'hf4

altera_up_ps2 my_ps2 (
    .clk(clk),
    .reset(~resetn), 
    .the_command(tx_cmd),
    .send_command(tx_send),
    .PS2_CLK(PS2_CLK),
    .PS2_DAT(PS2_DAT),
    .command_was_sent(cmd_sent),
    .error_communication_timed_out(cmd_err),
    .received_data(rx_data),
    .received_data_en(rx_en)
);

reg [2:0] state;
localparam  INIT_SEND = 3'd0;
localparam  INIT_WAIT = 3'd1;
localparam  INIT_ACK = 3'd2;
localparam  BYTE0 = 3'd3;
localparam  XMOVE = 3'd4;
localparam  YMOVE = 3'd5;

reg [7:0] b0, b1, b2;
reg leftbutn, leftbutn_prev;

// anything on mouse done like movement = 3 bytes sent
// b0 = some info ie [5]=Y_sign, [4]=X_sign, [3]=always 1, [0]=Left click
// b1 = X delta (8-bit, combines with b0[4] for 9-bit signed)
// rx_data = Y delta (8-bit, combines with b0[5] for 9-bit signed)

wire signed [10:0] dx = $signed({b0[4], b0[4], b1});
//wire signed [10:0] dy = $signed({b0[5], b0[5], b2});
wire signed [10:0] dy = $signed({b0[5], b0[5], rx_data});

wire signed [11:0] next_x = $signed({2'b0, mouse_x}) + dx;
wire signed [11:0] next_y = $signed({2'b0, mouse_y}) - dy; // VGA Y flipped from mouse Y

always@ (posedge clk) begin
    if (!resetn) begin
        state <= INIT_SEND;
        tx_cmd <= 8'hf4; // SHould allow Data reporting to start
        tx_send <= 1'b0;
        mouse_x <= 10'd320;
        mouse_y <= 10'd240;
        leftbutn <= 1'b0;
        leftbutn_prev <= 1'b0;
        b0 <= 8'd0;
        b1 <= 8'd0;
    end else begin
        leftbutn_prev <= leftbutn;
        case (state) 
            INIT_SEND: begin
                tx_cmd <= 8'hF4;
                tx_send <= 1'b1;
                state <= INIT_WAIT;
            end 

            INIT_WAIT: begin
                if (cmd_sent || cmd_err) begin
                    tx_send <= 1'b0;
                    state   <= INIT_ACK;
                    end
                end

            INIT_ACK: begin
                if (rx_en && rx_data == 8'hFA)
                    state <= BYTE0;
            end

            BYTE0: begin
                if (rx_en && rx_data[3]) begin // that 3rd bit is always 1 and ig we can use it here for checking sync
                    b0 <= rx_data;
                    state <= XMOVE;
                end
            end

            XMOVE: begin
                if (rx_en) begin 
                    b1 <= rx_data;
                    state <= YMOVE;
                end
            end

            YMOVE: begin
                if (rx_en) begin 
                    //b2 <= rx_data;
                    leftbutn <= b0[0];
                    mouse_x <= (next_x < 0) ? 10'd0 : (next_x > 639) ? 10'd639 : next_x[9:0];
                    mouse_y <= (next_y < 0) ? 10'd0 : (next_y > 479) ? 10'd479 : next_y[9:0];
                    state <= BYTE0;
                end
            end

            default: state <= INIT_SEND;
        endcase
    end 
end 

assign leftclick = leftbutn & ~leftbutn_prev; 

endmodule