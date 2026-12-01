`timescale 1ns / 1ps
`define TB_TIMEOUT_NS 64'd100_000_000

module tb_fnd_mon #(
    parameter SEG_AL  = 0,
    parameter SEL_AL  = 0,
    parameter S0_LEFT = 1
)(
    input wire       clk,
    input wire [7:0] ar_seg,
    input wire [7:0] ar_sel
);
    wire [7:0] sel_n = ar_sel ^ {8{SEL_AL != 0}};
    wire [7:0] seg_n = ar_seg ^ {8{SEG_AL != 0}};

    reg [7:0] frame [0:7];
    reg [7:0] seen  = 8'h00;
    reg [7:0] sel_d = 8'h00;
    integer   bad   = 0;
    integer   run   = 0;
    integer   dwell = 0;
    integer   i;
    integer   p;

    always @(negedge clk) begin
        p = -1;
        for (i = 0; i < 8; i = i + 1)
            if (sel_n === (8'd1 << i))
                p = (S0_LEFT != 0) ? i : 7 - i;
        if (p < 0)
            bad = bad + 1;
        else begin
            frame[p] = seg_n;
            seen[p]  = 1'b1;
        end
        if (sel_n !== sel_d) begin
            dwell = run;
            run   = 1;
        end else
            run = run + 1;
        sel_d = sel_n;
    end
endmodule

module tb_smart_apartment_top;
    `include "tb_util.vh"
    `include "sa_defs.vh"

    localparam F     = 10000;
    localparam DWELL = 10;

    reg clk = 1'b0;
    always #500 clk = ~clk;

    reg [11:0] keypad = 12'h000;
    reg [7:0]  dip    = 8'b1000_1110;

    wire       servo0, piezo0, lcd_rs0, lcd_rw0, lcd_e0;
    wire [3:0] step0, led_r0, led_g0, led_b0;
    wire [7:0] lcd_data0, ar_seg0, ar_sel0, seg0;

    smart_apartment_top #(.CLK_FREQ(F)) dut0 (
        .clk(clk), .keypad(keypad), .dip(dip),
        .servo(servo0), .step(step0), .led_r(led_r0), .led_g(led_g0), .led_b(led_b0),
        .piezo(piezo0), .lcd_rs(lcd_rs0), .lcd_rw(lcd_rw0), .lcd_e(lcd_e0), .lcd_data(lcd_data0),
        .ar_seg(ar_seg0), .ar_sel(ar_sel0), .seg(seg0)
    );

    wire       servo1, piezo1, lcd_rs1, lcd_rw1, lcd_e1;
    wire [3:0] step1, led_r1, led_g1, led_b1;
    wire [7:0] lcd_data1, ar_seg1, ar_sel1, seg1;

    smart_apartment_top #(
        .CLK_FREQ(F), .KEY_ACTIVE_LOW(1), .FND_SEG_ACTIVE_LOW(1), .FND_SEL_ACTIVE_LOW(0),
        .FND_S0_LEFT(0), .FND1_SEG_ACTIVE_LOW(1)
    ) dut1 (
        .clk(clk), .keypad(~keypad), .dip(dip),
        .servo(servo1), .step(step1), .led_r(led_r1), .led_g(led_g1), .led_b(led_b1),
        .piezo(piezo1), .lcd_rs(lcd_rs1), .lcd_rw(lcd_rw1), .lcd_e(lcd_e1), .lcd_data(lcd_data1),
        .ar_seg(ar_seg1), .ar_sel(ar_sel1), .seg(seg1)
    );

    tb_fnd_mon #(.SEG_AL(0), .SEL_AL(1), .S0_LEFT(1)) mon0 (.clk(clk), .ar_seg(ar_seg0), .ar_sel(ar_sel0));
    tb_fnd_mon #(.SEG_AL(1), .SEL_AL(0), .S0_LEFT(0)) mon1 (.clk(clk), .ar_seg(ar_seg1), .ar_sel(ar_sel1));

    integer pz0 = 0;
    integer pz1 = 0;
    reg     piezo0_d = 1'b0;
    reg     piezo1_d = 1'b0;

    always @(posedge clk) begin
        if (piezo0 !== piezo0_d) pz0 = pz0 + 1;
        if (piezo1 !== piezo1_d) pz1 = pz1 + 1;
        piezo0_d = piezo0;
        piezo1_d = piezo1;
    end

    function [7:0] dec;
        input [3:0] d;
        begin
            case (d)
                4'd0:    dec = 8'h3F;
                4'd1:    dec = 8'h06;
                4'd2:    dec = 8'h5B;
                4'd3:    dec = 8'h4F;
                4'd4:    dec = 8'h66;
                4'd5:    dec = 8'h6D;
                4'd6:    dec = 8'h7D;
                4'd7:    dec = 8'h07;
                4'd8:    dec = 8'h7F;
                4'd9:    dec = 8'h6F;
                default: dec = 8'h00;
            endcase
        end
    endfunction

    function [7:0] exp_at;
        input integer p;
        input [7:0]   cf;
        begin
            case (p)
                0:       exp_at = 8'h77;
                3:       exp_at = dec(cf[3:0]);
                4:       exp_at = 8'h7C;
                7:       exp_at = dec(cf[7:4]);
                default: exp_at = 8'h00;
            endcase
        end
    endfunction

    task tick(input integer n);
        begin
            repeat (n) @(negedge clk);
        end
    endtask

    task check_frames(input [8*96-1:0] msg);
        integer p;
        begin
            mon0.seen = 8'h00; mon0.bad = 0;
            mon1.seen = 8'h00; mon1.bad = 0;
            tick(DWELL * 8 * 2 + 2);
            tb_check(mon0.seen == 8'hFF && mon1.seen == 8'hFF, msg);
            tb_check_eq(mon0.bad, 0, msg);
            tb_check_eq(mon1.bad, 0, msg);
            tb_check_eq(mon0.dwell, DWELL, msg);
            tb_check_eq(mon1.dwell, DWELL, msg);
            for (p = 0; p < 8; p = p + 1) begin
                tb_check_eq(mon0.frame[p], exp_at(p, dut0.car_floor), msg);
                tb_check_eq(mon1.frame[p], exp_at(p, dut1.car_floor), msg);
            end
        end
    endtask

    task check_home(input [3:0] f, input [8*96-1:0] msg);
        begin
            tb_check_eq(dut0.home_floor, f, msg);
            tb_check_eq(dut1.home_floor, f, msg);
            tb_check_eq(seg0, dec(f), msg);
            tb_check_eq(seg1, dec(f) ^ 8'hFF, msg);
        end
    endtask

    initial begin
        tick(20);
        tb_check(dut0.rst === 1'b1 && dut1.rst === 1'b1, "power-on: core rst high");
        check_home(4'd2, "power-on: 1-digit FND shows floor 2");
        check_frames("power-on reset: 8-digit FND scans A/b and floors");

        @(negedge clk); dip[7] = 1'b0;
        tick(400);
        tb_check(dut0.rst === 1'b0 && dut1.rst === 1'b0, "DIP8 off: rst released");
        check_home(4'd7, "DIP8 off: home floor 7 on 1-digit FND");
        tb_check(dut0.car_floor[3:0] >= 4'd1 && dut0.car_floor[3:0] <= 4'd9 &&
                 dut0.car_floor[7:4] >= 4'd1 && dut0.car_floor[7:4] <= 4'd9, "car floors 1..9");
        tb_check_eq(dut0.car_floor, dut1.car_floor, "both tops share LFSR start floors");
        check_frames("running: 8-digit FND A/b and floors");
        tb_check_eq(dut0.house_state, HS_HOME, "running: HOME");

        pz0 = 0; pz1 = 0;
        @(negedge clk); keypad[KEY_HASH] = 1'b1;
        tick(200);
        @(negedge clk); keypad[KEY_HASH] = 1'b0;
        tick(1200);
        tb_check_eq(dut0.house_state, HS_PREP_OUT, "'#' active-high key: PREP_OUT");
        tb_check_eq(dut1.house_state, HS_PREP_OUT, "'#' active-low key: PREP_OUT");
        tb_check(pz0 > 20 && pz1 > 20, "'#' confirm sound reaches piezo");
        tb_check_eq(led_r0, 4'hF, "PREP_OUT LED reaches top port");

        @(negedge clk); dip[0] = 1'b1; dip[1] = 1'b0; dip[2] = 1'b0; dip[3] = 1'b0; dip[7] = 1'b1;
        tick(300);
        tb_check(dut0.rst === 1'b1 && dut1.rst === 1'b1, "DIP8 on while running: rst high");
        check_home(4'd7, "reset while running: 1-digit FND keeps floor 7");
        check_frames("reset while running: 8-digit FND keeps scanning");
        tb_check(step0 === 4'b0000 && piezo0 === 1'b0, "reset: step and piezo stopped");

        @(negedge clk); dip[7] = 1'b0;
        tick(400);
        check_home(4'd8, "release with DIP1~4=1000: home floor 8");
        check_frames("after second reset: FND matches new start floors");

        tb_finish;
    end
endmodule
