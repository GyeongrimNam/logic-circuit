`timescale 1ns / 1ps
`define TB_TIMEOUT_NS 2000000000

module tb_tone_mon #(
    parameter GAPN = 60
)(
    input wire clk,
    input wire pz
);
    integer n       = 0;
    integer since   = 0;
    integer last_iv = 0;
    integer iv;
    integer notes [0:31];
    reg     prev    = 1'b0;

    always @(negedge clk) begin
        if (pz !== prev) begin
            iv = since + 1;
            if (iv == last_iv && iv < GAPN && n < 32 && (n == 0 || notes[n-1] != iv)) begin
                notes[n] = iv;
                n = n + 1;
            end
            last_iv = iv;
            since   = 0;
        end else begin
            since = since + 1;
            if (since == GAPN && n < 32 && (n == 0 || notes[n-1] != 0)) begin
                notes[n] = 0;
                n = n + 1;
            end
        end
        prev = pz;
    end
endmodule

module tb_home;
    `include "tb_util.vh"
    `include "sa_defs.vh"

    localparam F         = 10000;
    localparam SV_FRAME  = 200;
    localparam SV_CLOSE  = 7;
    localparam SV_OPEN   = 15;
    localparam ST_NORMAL = 50;
    localparam ST_SLOW   = 200;
    localparam N_C4      = 19;
    localparam N_E4      = 15;
    localparam N_G4      = 13;
    localparam N_C5      = 10;
    localparam D_CONFIRM = 1000;
    localparam D_WARN    = 6500;
    localparam D_ARRIVE  = 4000;
    localparam D_WELCOME = 6000;

    localparam [127:0] L1      = "SMART HOME  F:7 ";
    localparam [127:0] L_HOME  = "WELCOME HOME    ";
    localparam [127:0] L_PREP  = "READY TO GO     ";
    localparam [127:0] L_AWAY  = "AWAY MODE       ";
    localparam [127:0] L_RET   = "COMING HOME     ";
    localparam [127:0] L_SLEEP = "SLEEP MODE      ";

    reg     clk = 1'b0;
    integer cyc = 0;
    always #500 clk = ~clk;
    always @(posedge clk) cyc <= cyc + 1;

    reg       rst   = 1'b1;
    reg [2:0] hs    = HS_HOME;
    reg       door  = 1'b0;
    reg [3:0] hfloor = 4'd7;
    reg       warn  = 1'b0;
    reg       conf  = 1'b0;
    reg       arr   = 1'b0;
    reg       wel   = 1'b0;

    wire       servo, piezo, lcd_rs, lcd_rw, lcd_e;
    wire [3:0] step, led_r, led_g, led_b;
    wire [7:0] lcd_data;

    home_top #(.CLK_FREQ(F)) dut (
        .clk(clk), .rst(rst), .house_state(hs), .door_open(door), .home_floor(hfloor),
        .warning(warn), .confirm_event(conf), .arrival_event(arr), .welcome_event(wel),
        .servo(servo), .step(step), .led_r(led_r), .led_g(led_g), .led_b(led_b),
        .piezo(piezo), .lcd_rs(lcd_rs), .lcd_rw(lcd_rw), .lcd_e(lcd_e), .lcd_data(lcd_data)
    );

    reg rst1  = 1'b1;
    reg door1 = 1'b0;
    reg wel1  = 1'b0;

    wire       servo1, piezo1, lcd_rs1, lcd_rw1, lcd_e1;
    wire [3:0] step1, led_r1, led_g1, led_b1;
    wire [7:0] lcd_data1;

    home_top dut1 (
        .clk(clk), .rst(rst1), .house_state(HS_HOME), .door_open(door1), .home_floor(4'd7),
        .warning(1'b0), .confirm_event(1'b0), .arrival_event(1'b0), .welcome_event(wel1),
        .servo(servo1), .step(step1), .led_r(led_r1), .led_g(led_g1), .led_b(led_b1),
        .piezo(piezo1), .lcd_rs(lcd_rs1), .lcd_rw(lcd_rw1), .lcd_e(lcd_e1), .lcd_data(lcd_data1)
    );

    tb_tone_mon #(.GAPN(60))   mon  (.clk(clk), .pz(piezo));
    tb_tone_mon #(.GAPN(5000)) mon1 (.clk(clk), .pz(piezo1));

    reg       lcd_e_d    = 1'b0;
    reg       lcd_wait80 = 1'b0;
    integer   lcd_n      = 0;
    reg [8:0] lcd_buf [0:63];

    always @(negedge clk) begin
        if (lcd_e_d === 1'b1 && lcd_e === 1'b0) begin
            if (lcd_wait80 && lcd_rs === 1'b0 && lcd_data === 8'h80)
                lcd_wait80 = 1'b0;
            if (!lcd_wait80 && lcd_n < 64) begin
                lcd_buf[lcd_n] = {lcd_rs, lcd_data};
                lcd_n = lcd_n + 1;
            end
        end
        lcd_e_d = lcd_e;
    end

    reg       lcd_e1_d   = 1'b0;
    integer   lcd1_n     = 0;
    integer   lcd1_first = -1;
    integer   lcd1_fall  = 0;
    integer   lcd1_viol  = 0;
    integer   lcd1_rel   = 0;
    reg [8:0] lcd1_last  = 9'h000;

    always @(negedge clk) begin
        if (lcd_e1 === 1'b1 && lcd_e1_d === 1'b0) begin
            if (lcd1_n == 0)
                lcd1_first = cyc - lcd1_rel;
            else if (cyc - lcd1_fall < ((lcd1_last == 9'h001) ? 2000 : 50))
                lcd1_viol = lcd1_viol + 1;
        end
        if (lcd_e1 === 1'b0 && lcd_e1_d === 1'b1) begin
            lcd1_fall = cyc;
            lcd1_last = {lcd_rs1, lcd_data1};
            lcd1_n    = lcd1_n + 1;
        end
        lcd_e1_d = lcd_e1;
    end

    reg  sv_sel = 1'b0;
    wire sv_w   = sv_sel ? servo1 : servo;

    integer scen_err = 0;
    integer hi, per, iv, ok;

    task tick(input integer n);
        begin
            repeat (n) @(negedge clk);
        end
    endtask

    task scen_begin;
        begin
            scen_err = tb_errors;
        end
    endtask

    task scen_end(input [8*48-1:0] name);
        begin
            if (tb_errors == scen_err)
                $display("[PASS] %0s", name);
            else
                $display("[FAIL] %0s (%0d errors)", name, tb_errors - scen_err);
        end
    endtask

    task servo_measure(input sel, output integer w, output integer p);
        begin
            sv_sel = sel;
            @(negedge clk);
            while (sv_w !== 1'b0) @(negedge clk);
            while (sv_w !== 1'b1) @(negedge clk);
            w = 0;
            p = 0;
            while (sv_w === 1'b1) begin w = w + 1; p = p + 1; @(negedge clk); end
            while (sv_w === 1'b0) begin p = p + 1; @(negedge clk); end
        end
    endtask

    task step_measure(output integer t, output integer good);
        reg [3:0] a;
        begin
            @(negedge clk);
            a = step;
            while (step === a) @(negedge clk);
            a = step;
            t = 0;
            while (step === a) begin t = t + 1; @(negedge clk); end
            good = ((a === 4'b1000) && (step === 4'b0100)) ||
                   ((a === 4'b0100) && (step === 4'b0010)) ||
                   ((a === 4'b0010) && (step === 4'b0001)) ||
                   ((a === 4'b0001) && (step === 4'b1000));
        end
    endtask

    task check_step(input integer expect_iv, input [8*96-1:0] msg);
        begin
            step_measure(iv, ok);
            step_measure(iv, ok);
            tb_check_eq(iv, expect_iv, msg);
            tb_check(ok == 1, msg);
        end
    endtask

    task check_step_stopped(input integer n, input [8*96-1:0] msg);
        integer k, bad;
        begin
            bad = 0;
            for (k = 0; k < n; k = k + 1) begin
                @(negedge clk);
                if (step !== 4'b0000) bad = bad + 1;
            end
            tb_check(bad == 0, msg);
        end
    endtask

    task check_servo(input sel, input integer expect_hi, input integer expect_per, input [8*96-1:0] msg);
        begin
            servo_measure(sel, hi, per);
            servo_measure(sel, hi, per);
            tb_check_eq(hi, expect_hi, msg);
            tb_check_eq(per, expect_per, msg);
        end
    endtask

    task check_led(input [3:0] r, input [3:0] g, input [3:0] b, input [8*96-1:0] msg);
        begin
            tb_check(led_r === r && led_g === g && led_b === b, msg);
        end
    endtask

    task clear_notes(input sel);
        begin
            @(posedge clk);
            if (sel) mon1.n = 0;
            else     mon.n  = 0;
        end
    endtask

    task check_notes(input sel, input integer cnt,
                     input integer a0, input integer a1, input integer a2,
                     input integer a3, input integer a4, input integer a5,
                     input [8*96-1:0] msg);
        begin
            tb_check_eq(sel ? mon1.n : mon.n, cnt, msg);
            if (cnt > 0) tb_check_eq(note_at(sel, 0), a0, msg);
            if (cnt > 1) tb_check_eq(note_at(sel, 1), a1, msg);
            if (cnt > 2) tb_check_eq(note_at(sel, 2), a2, msg);
            if (cnt > 3) tb_check_eq(note_at(sel, 3), a3, msg);
            if (cnt > 4) tb_check_eq(note_at(sel, 4), a4, msg);
            if (cnt > 5) tb_check_eq(note_at(sel, 5), a5, msg);
        end
    endtask

    function integer note_at(input sel, input integer k);
        begin
            note_at = sel ? mon1.notes[k] : mon.notes[k];
        end
    endfunction

    task expect_play(input integer dur, input [8*96-1:0] msg);
        begin
            tick(dur - 3);
            tb_check(dut.u_buzz.playing === 1'b1, msg);
            tick(6);
            tb_check(dut.u_buzz.playing === 1'b0, msg);
            tick(100);
        end
    endtask

    task lcd_wait(input integer n, input integer limit);
        integer k;
        begin
            k = 0;
            while (lcd_n < n && k < limit) begin
                @(negedge clk);
                k = k + 1;
            end
        end
    endtask

    task lcd_check_frame(input integer off, input [127:0] l1, input [127:0] l2, input [8*96-1:0] msg);
        integer k;
        begin
            tb_check_eq(lcd_buf[off], 9'h080, msg);
            for (k = 0; k < 16; k = k + 1)
                tb_check_eq(lcd_buf[off + 1 + k], {1'b1, l1[8 * (15 - k) +: 8]}, msg);
            tb_check_eq(lcd_buf[off + 17], 9'h0C0, msg);
            for (k = 0; k < 16; k = k + 1)
                tb_check_eq(lcd_buf[off + 18 + k], {1'b1, l2[8 * (15 - k) +: 8]}, msg);
        end
    endtask

    task lcd_check_line2(input [127:0] l2, input [8*96-1:0] msg);
        begin
            @(posedge clk);
            lcd_n      = 0;
            lcd_wait80 = 1'b1;
            lcd_wait(34, 3000);
            tb_check(lcd_n >= 34, msg);
            lcd_check_frame(0, L1, l2, msg);
        end
    endtask

    initial begin
        scen_begin;
        tick(5);
        tb_check(step === 4'b0000 && piezo === 1'b0 && servo === 1'b0 && lcd_e === 1'b0,
                 "reset: step/piezo/servo/lcd_e low");
        tb_check(lcd_rw === 1'b0, "lcd_rw always 0");
        @(negedge clk);
        rst = 1'b0;
        lcd_wait(38, 5000);
        tb_check(lcd_n >= 38, "LCD init: 38 bytes written");
        tb_check_eq(lcd_buf[0], 9'h038, "LCD init 0x38");
        tb_check_eq(lcd_buf[1], 9'h00C, "LCD init 0x0C");
        tb_check_eq(lcd_buf[2], 9'h006, "LCD init 0x06");
        tb_check_eq(lcd_buf[3], 9'h001, "LCD init 0x01");
        lcd_check_frame(4, L1, L_HOME, "LCD init frame HOME");
        lcd_check_line2(L_HOME, "LCD periodic refresh HOME");
        tb_check(lcd_rw === 1'b0, "lcd_rw always 0");
        scen_end("0 reset + LCD init sequence (scenario 6)");

        scen_begin;
        check_servo(0, SV_CLOSE, SV_FRAME, "HOME servo closed");
        check_led(4'hF, 4'hF, 4'hF, "HOME LED white");
        check_step(ST_NORMAL, "HOME step normal");
        scen_end("0 HOME outputs after reset");

        scen_begin;
        clear_notes(0);
        @(negedge clk); hs = HS_PREP_OUT; conf = 1'b1;
        @(negedge clk); conf = 1'b0;
        check_led(4'hF, 4'hF, 4'hF, "PREP LED white");
        expect_play(D_CONFIRM, "confirm length");
        check_notes(0, 2, N_G4, 0, 0, 0, 0, 0, "confirm notes G4");
        check_step(ST_NORMAL, "PREP step normal");
        lcd_check_line2(L_PREP, "LCD PREP");
        clear_notes(0);
        @(negedge clk); door = 1'b1; arr = 1'b1;
        @(negedge clk); arr = 1'b0;
        expect_play(D_ARRIVE, "arrival length");
        check_notes(0, 3, N_E4, N_C4, 0, 0, 0, 0, "arrival notes E4 C4");
        check_servo(0, SV_OPEN, SV_FRAME, "PREP arrival door open");
        @(negedge clk); hs = HS_AWAY; door = 1'b0;
        check_servo(0, SV_CLOSE, SV_FRAME, "AWAY door closed");
        check_led(4'h0, 4'h0, 4'h0, "AWAY LED off");
        check_step_stopped(500, "AWAY step stopped");
        lcd_check_line2(L_AWAY, "LCD AWAY");
        scen_end("1 outbound HOME->PREP->AWAY");

        scen_begin;
        clear_notes(0);
        @(negedge clk); hs = HS_RETURNING; conf = 1'b1;
        @(negedge clk); conf = 1'b0;
        expect_play(D_CONFIRM, "return confirm length");
        check_notes(0, 2, N_G4, 0, 0, 0, 0, 0, "return confirm notes");
        check_led(4'h0, 4'h0, 4'h0, "RETURNING LED off");
        check_step_stopped(300, "RETURNING step stopped");
        lcd_check_line2(L_RET, "LCD RETURNING");
        clear_notes(0);
        @(negedge clk); hs = HS_HOME; door = 1'b1; wel = 1'b1;
        @(negedge clk); wel = 1'b0;
        expect_play(D_WELCOME, "welcome length");
        check_notes(0, 5, N_C4, N_E4, N_G4, N_C5, 0, 0, "welcome notes C4 E4 G4 C5");
        check_servo(0, SV_OPEN, SV_FRAME, "return door open");
        check_led(4'hF, 4'hF, 4'hF, "return LED white");
        check_step(ST_NORMAL, "return step normal");
        @(negedge clk); door = 1'b0;
        check_servo(0, SV_CLOSE, SV_FRAME, "return door closed after stop");
        lcd_check_line2(L_HOME, "LCD HOME after return");
        scen_end("2 return AWAY->RETURNING->HOME");

        scen_begin;
        clear_notes(0);
        @(negedge clk); hs = HS_SLEEP;
        @(negedge clk);
        expect_play(D_CONFIRM, "sleep on confirm length");
        check_notes(0, 2, N_G4, 0, 0, 0, 0, 0, "sleep on confirm notes");
        check_led(4'b0001, 4'b0001, 4'b0000, "SLEEP LED dim orange");
        check_step(ST_SLOW, "SLEEP step slow");
        lcd_check_line2(L_SLEEP, "LCD SLEEP");
        tb_check(mon.n == 2, "SLEEP: no extra sound");
        clear_notes(0);
        @(negedge clk); hs = HS_HOME;
        @(negedge clk);
        expect_play(D_CONFIRM, "sleep off confirm length");
        check_notes(0, 2, N_G4, 0, 0, 0, 0, 0, "sleep off confirm notes");
        check_led(4'hF, 4'hF, 4'hF, "HOME LED white again");
        check_step(ST_NORMAL, "HOME step normal again");
        scen_end("3 sleep HOME<->SLEEP");

        scen_begin;
        clear_notes(0);
        @(negedge clk); warn = 1'b1;
        @(negedge clk); warn = 1'b0;
        expect_play(D_WARN, "warning length");
        check_notes(0, 6, N_C4, 0, N_C4, 0, N_C4, 0, "warning C4 x3 with gaps");
        scen_end("4 warning");

        scen_begin;
        clear_notes(0);
        @(negedge clk); hs = HS_PREP_OUT; door = 1'b1; conf = 1'b1; arr = 1'b1;
        @(negedge clk); conf = 1'b0; arr = 1'b0;
        expect_play(D_ARRIVE, "confirm+arrival same edge: arrival wins");
        check_notes(0, 3, N_E4, N_C4, 0, 0, 0, 0, "confirm+arrival notes");
        @(negedge clk); hs = HS_HOME; door = 1'b0;
        tick(100);
        clear_notes(0);
        @(negedge clk); wel = 1'b1;
        @(negedge clk); wel = 1'b0;
        tick(500);
        @(negedge clk); conf = 1'b1;
        @(negedge clk); conf = 1'b0;
        expect_play(D_CONFIRM, "new event overrides playing sound");
        check_notes(0, 3, N_C4, N_G4, 0, 0, 0, 0, "welcome cut by confirm");
        scen_end("5 simultaneous events and override");

        scen_begin;
        @(negedge clk); rst1 = 1'b0; lcd1_rel = cyc;
        check_servo(1, 700, 20000, "1MHz servo closed 700/20000");
        @(negedge clk); door1 = 1'b1;
        check_servo(1, 1500, 20000, "1MHz servo open 1500/20000");
        clear_notes(1);
        @(negedge clk); wel1 = 1'b1;
        @(negedge clk); wel1 = 1'b0;
        tick(600000 + 6000);
        check_notes(1, 5, 1911, 1517, 1276, 956, 0, 0, "1MHz half periods 1911 1517 1276 956");
        tb_check(lcd1_first >= 40000, "1MHz LCD power-on wait >= 40ms");
        tb_check(lcd1_n >= 38, "1MHz LCD init and first frame written");
        tb_check_eq(lcd1_viol, 0, "1MHz LCD command gap >= 50us, clear >= 2ms");
        scen_end("7 1MHz default timing");

        tb_finish;
    end
endmodule
