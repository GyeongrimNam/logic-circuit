`timescale 1ns / 1ps
// house_ctrl 검증: U-HS-1 ~ U-HS-6 (전이표 architecture.md 6절)
module tb_house_ctrl;

`include "tb_util.vh"
`include "sa_defs.vh"

reg clk = 0, rst = 1, sleep_req = 0, outbound_accept = 0, return_accept = 0;
reg pe = 0, de = 0, ds = 0, td = 0;
reg [1:0] ct = CT_NONE;
wire [2:0] hs; wire door, rr, ob_ready;

house_ctrl dut(.clk(clk), .rst(rst), .sleep_req(sleep_req), .outbound_accept(outbound_accept),
    .return_accept(return_accept), .pickup_event(pe), .depart_event(de), .destination_event(ds),
    .trip_done(td), .call_type(ct), .house_state(hs), .door_open(door),
    .return_ready(rr), .outbound_ready(ob_ready));

always #500 clk = ~clk;

// 한 클럭 동안 입력을 주고 에지 직후 #1에서 결과 확인
task pulse_ev(input p, input d, input s, input t, input [1:0] c);
    begin
        @(negedge clk); pe = p; de = d; ds = s; td = t; ct = c;
        @(posedge clk); #1; pe = 0; de = 0; ds = 0; td = 0; ct = CT_NONE;
    end
endtask
task idle(input integer n); begin repeat (n) @(posedge clk); #1; end endtask

initial begin
    #1200 rst = 0; idle(1);
    tb_check_eq(hs, HS_HOME, "reset: HOME");
    tb_check(door === 0 && rr === 0, "reset: door closed, return_ready 0");
    tb_check(ob_ready === 1, "HOME, door closed, no sleep: outbound_ready 1");

    // U-HS-1: HOME <-> SLEEP, SLEEP 중 outbound_ready 0
    sleep_req = 1; idle(2);
    tb_check_eq(hs, HS_SLEEP, "U-HS-1 HOME -> SLEEP (door closed, DIP5 on)");
    tb_check(ob_ready === 0, "U-HS-1 SLEEP: outbound_ready 0");
    sleep_req = 0; idle(2);
    tb_check_eq(hs, HS_HOME, "U-HS-1 SLEEP -> HOME");

    // 외출: HOME -> PREP_OUT
    @(negedge clk); outbound_accept = 1; @(posedge clk); #1; outbound_accept = 0;
    tb_check_eq(hs, HS_PREP_OUT, "U-HS-1 HOME -> PREP_OUT on outbound_accept");
    tb_check(ob_ready === 0, "PREP_OUT: outbound_ready 0");

    // U-HS-2: 일반 호출 이벤트 무시 (call_type NORMAL / NONE)
    pulse_ev(1, 1, 1, 1, CT_NORMAL);
    tb_check(hs === HS_PREP_OUT && door === 0 && rr === 0, "U-HS-2 NORMAL events ignored");
    // 귀가 종류의 이벤트는 외출 준비에 영향 없음
    pulse_ev(1, 1, 0, 0, CT_RETURN);
    tb_check(hs === HS_PREP_OUT && door === 0, "RETURN pickup/depart do not affect PREP_OUT or door");

    // U-HS-3 / U-HS-6: 문 열림·닫힘 (이벤트와 같은 에지)
    pulse_ev(1, 0, 0, 0, CT_OUTBOUND);
    tb_check(door === 1, "U-HS-6 OUTBOUND pickup opens door on the same edge");
    pulse_ev(0, 1, 0, 0, CT_OUTBOUND);
    tb_check(door === 0 && hs === HS_AWAY, "U-HS-6 OUTBOUND depart: door closes, AWAY on the same edge");
    tb_check(rr === 0, "return_ready 0 before trip_done");

    // AWAY: 취침 요청 무시
    sleep_req = 1; idle(3);
    tb_check_eq(hs, HS_AWAY, "AWAY ignores sleep_req");
    sleep_req = 0;

    pulse_ev(0, 0, 1, 0, CT_OUTBOUND);
    tb_check(rr === 0 && hs === HS_AWAY, "OUTBOUND destination_event alone: no return_ready");
    pulse_ev(0, 0, 0, 1, CT_OUTBOUND);
    tb_check(rr === 1, "U-HS-3 return_ready set at OUTBOUND trip_done");
    idle(5);
    tb_check(rr === 1 && hs === HS_AWAY, "return_ready stays");

    // 귀가
    @(negedge clk); return_accept = 1; @(posedge clk); #1; return_accept = 0;
    tb_check(hs === HS_RETURNING && rr === 0, "AWAY -> RETURNING, return_ready cleared");
    pulse_ev(1, 1, 0, 0, CT_RETURN);
    tb_check(hs === HS_RETURNING && door === 0, "RETURN pickup/depart: no door change");
    sleep_req = 1;                                  // 귀가 도중 취침 요청
    pulse_ev(0, 0, 1, 0, CT_RETURN);
    tb_check(hs === HS_HOME && door === 1, "U-HS-6 RETURN destination: HOME and door opens on the same edge");
    idle(3);
    tb_check(hs === HS_HOME, "U-HS-4 HOME with open door: no SLEEP");
    tb_check(ob_ready === 0, "door open: outbound_ready 0");
    pulse_ev(0, 0, 0, 1, CT_RETURN);
    tb_check(door === 0 && hs === HS_HOME, "U-HS-6 RETURN trip_done closes door (still HOME this edge)");
    idle(1);
    tb_check_eq(hs, HS_SLEEP, "U-HS-4 door closed + DIP5 on -> SLEEP (next cycle)");
    sleep_req = 0; idle(2);
    tb_check_eq(hs, HS_HOME, "SLEEP -> HOME");

    // U-HS-5: outbound_accept와 취침 조건 동시 -> PREP_OUT
    @(negedge clk); sleep_req = 1; outbound_accept = 1; @(posedge clk); #1; outbound_accept = 0;
    tb_check_eq(hs, HS_PREP_OUT, "U-HS-5 outbound_accept wins over sleep in HOME");
    sleep_req = 0;

    // 정의되지 않은 상태 -> HOME
    @(negedge clk); dut.house_state = 3'd7; @(posedge clk); #1;
    tb_check_eq(hs, HS_HOME, "undefined state returns to HOME");

    // 비동기 리셋
    @(negedge clk); outbound_accept = 1; @(posedge clk); #1; outbound_accept = 0;
    pulse_ev(1, 0, 0, 0, CT_OUTBOUND);
    rst = 1; #1;
    tb_check(hs === HS_HOME && door === 0 && rr === 0, "async reset clears state, door, return_ready");
    tb_finish;
end
endmodule
