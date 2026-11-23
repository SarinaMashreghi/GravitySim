// TEMPORARY timing-test wrapper for force_pe (not part of the real design).
// Random stimulus from an LFSR -> input regs -> force_pe -> output regs -> XOR-reduce -> LEDR.
// Everything is reg-to-reg so TimeQuest reports real slack, and the XOR-reduce keeps
// every output bit alive so Quartus can't optimise force_pe away.
module force_pe_timing_top (CLOCK_50, KEY, LEDR);
    input  wire       CLOCK_50;
    input  wire [3:0] KEY;
    output wire [9:0] LEDR;

    localparam DW = 40;
    localparam AW = 48;

    wire resetn = KEY[0];

    // random bit stream -> 5*DW bit shift register of stimulus
    wire [15:0] rnd;
    lfsr_16b lfsr (.clk(CLOCK_50), .resetn(resetn), .enable(1'b1), .out(rnd));

    reg [5*DW-1:0] stim;
    always @(posedge CLOCK_50)
        stim <= {stim[5*DW-2:0], rnd[0] ^ rnd[7]};

    // input registers
    reg signed [DW-1:0] xi, yi, xj, yj, mj;
    reg valid_in;
    always @(posedge CLOCK_50) begin
        xi <= stim[0*DW +: DW];
        yi <= stim[1*DW +: DW];
        xj <= stim[2*DW +: DW];
        yj <= stim[3*DW +: DW];
        mj <= stim[4*DW +: DW];
        valid_in <= rnd[3] | rnd[9];
    end

    wire signed [AW-1:0] ax, ay;
    wire valid_out;

    force_pe #(.DATA_WIDTH(DW), .ACC_WIDTH(AW)) dut (
        .clk(CLOCK_50), .resetn(resetn), .valid_in(valid_in),
        .xi(xi), .yi(yi), .xj(xj), .yj(yj), .g_mj(mj),
        .ax(ax), .ay(ay), .valid_out(valid_out)
    );

    // output registers + reduction
    reg signed [AW-1:0] ax_q, ay_q;
    reg vo_q;
    always @(posedge CLOCK_50) begin
        ax_q <= ax;
        ay_q <= ay;
        vo_q <= valid_out;
    end

    reg red;
    always @(posedge CLOCK_50)
        red <= (^ax_q) ^ (^ay_q);

    assign LEDR = {8'b0, vo_q, red};
endmodule
