`timescale 1ns / 1ps
`include "sa_params.vh"
module fnd_display #(
    parameter CLK_FREQ            = `SA_CLK_FREQ,
    parameter FND_DIGIT_US        = 1000,
    parameter FND_SEG_ACTIVE_LOW  = 0,
    parameter FND_SEL_ACTIVE_LOW  = 0,
    parameter FND_S0_LEFT         = 1,
    parameter FND1_SEG_ACTIVE_LOW = 0
)(
    input  wire       clk,
    input  wire [7:0] car_floor,
    input  wire [3:0] home_floor,
    output wire [7:0] ar_seg,
    output wire [7:0] ar_sel,
    output wire [7:0] seg
);
    localparam [31:0] DIGIT_RAW = CLK_FREQ / 1000 * FND_DIGIT_US / 1000;
    localparam [31:0] DIGIT_CYC = (DIGIT_RAW == 32'd0) ? 32'd1 : DIGIT_RAW;
    localparam [6:0]  CH_A      = 7'h77;
    localparam [6:0]  CH_B      = 7'h7C;
    localparam [7:0]  SEG_INV   = {8{FND_SEG_ACTIVE_LOW != 0}};
    localparam [7:0]  SEL_INV   = {8{FND_SEL_ACTIVE_LOW != 0}};
    localparam [7:0]  SEG1_INV  = {8{FND1_SEG_ACTIVE_LOW != 0}};

    wire [6:0] pat_a;
    wire [6:0] pat_b;
    wire [6:0] pat_home;

    seg7_decode u_dec_a    (.digit(car_floor[3:0]), .seg(pat_a));
    seg7_decode u_dec_b    (.digit(car_floor[7:4]), .seg(pat_b));
    seg7_decode u_dec_home (.digit(home_floor),     .seg(pat_home));

    reg [31:0] cnt   = 32'd0;
    reg [2:0]  pos   = 3'd0;
    reg [7:0]  seg_q = SEG_INV;
    reg [7:0]  sel_q = SEL_INV;
    reg [6:0]  pat;

    wire [2:0] phys = (FND_S0_LEFT != 0) ? pos : ~pos;

    always @(*) begin
        case (pos)
            3'd0:    pat = CH_A;
            3'd3:    pat = pat_a;
            3'd4:    pat = CH_B;
            3'd7:    pat = pat_b;
            default: pat = 7'h00;
        endcase
    end

    always @(posedge clk) begin
        seg_q <= {1'b0, pat} ^ SEG_INV;
        sel_q <= (8'd1 << phys) ^ SEL_INV;
        if (cnt >= DIGIT_CYC - 32'd1) begin
            cnt <= 32'd0;
            pos <= pos + 3'd1;
        end else begin
            cnt <= cnt + 32'd1;
        end
    end

    assign ar_seg = seg_q;
    assign ar_sel = sel_q;
    assign seg    = {1'b0, pat_home} ^ SEG1_INV;
endmodule
