`timescale 1ns / 1ps
// elevator_car 검증: U-CAR-1~8, E-3, E-4(일부), E-11, E-12
// CLK_FREQ = 4 (1초 = 4클럭). 이동 1초 = 4클럭, 일반·귀가 정차 2초 = 8, 외출 정차 5초 = 20, 하차 2초 = 8
// 기대 시각은 명세의 시간 규칙에서 계산한 값 (배정 수락 에지 e0 기준 오프셋)
`define TB_TIMEOUT_NS 64'd20_000_000
module tb_elevator_car;

`include "tb_util.vh"
`include "sa_defs.vh"

localparam SEC = 4;
reg clk = 0, rst = 1, init_valid = 0, assign_valid = 0;
reg [3:0] init_floor = 1, pickup = 0, dest = 0;
reg [1:0] call_type = CT_NONE;
wire [3:0] cur; wire [1:0] st, dir, actype, phase, ect;
wire [8:0] pend; wire [3:0] rem;
wire acc, pe, de, ds, td;

elevator_car #(.CLK_FREQ(SEC)) dut(.clk(clk), .rst(rst), .init_floor(init_floor), .init_valid(init_valid),
    .assign_valid(assign_valid), .pickup_floor(pickup), .destination_floor(dest), .call_type(call_type),
    .current_floor(cur), .state(st), .direction(dir), .pending_calls(pend), .remaining_time(rem),
    .active_call_type(actype), .phase(phase), .assign_accept(acc), .pickup_event(pe),
    .depart_event(de), .destination_event(ds), .trip_done(td), .event_call_type(ect));

always #500 clk = ~clk;

// ---------- 이벤트 로그 ----------
localparam K_PK = 1, K_DP = 2, K_DS = 3, K_DN = 4;
integer cyc = 0;
always @(posedge clk) cyc <= cyc + 1;
integer ev_n = 0;
integer ev_cyc [0:63]; integer ev_kind [0:63]; integer ev_floor [0:63]; integer ev_ct [0:63];

task add_ev(input integer kind, input integer ec, input [1:0] c);
    begin
        ev_cyc[ev_n] = ec; ev_kind[ev_n] = kind; ev_floor[ev_n] = cur; ev_ct[ev_n] = c;
        ev_n = ev_n + 1;
    end
endtask
always @(posedge clk) begin : mon
    reg p, d, t, dn; reg [1:0] c; integer ec;
    p = pe; d = de; t = ds; dn = td; c = ect; ec = cyc;
    if (p | d | t | dn) begin
        #1;
        if (p)  add_ev(K_PK, ec, c);
        if (d)  add_ev(K_DP, ec, c);
        if (t)  add_ev(K_DS, ec, c);
        if (dn) add_ev(K_DN, ec, c);
    end
end

// ---------- 보조 Task ----------
integer base = 0, acc_cyc = 0; reg got = 0, ok = 0;
task wait_edges(input integer n); begin repeat (n) @(posedge clk); #1; end endtask

task reset_car(input [3:0] fl);
    begin
        @(negedge clk); rst = 1; assign_valid = 0; init_valid = 0;
        @(negedge clk); rst = 0;
        @(negedge clk); init_floor = fl; init_valid = 1;
        @(posedge clk); #1; init_valid = 0;
        wait_edges(2); ev_n = 0;
        tb_check_eq(cur, fl, "init_floor loaded while IDLE");
    end
endtask

// 한 클럭 요청. 수락 여부(got)는 에지 직전의 조합 출력, acc_cyc = 수락 에지 번호
task send(input [1:0] t, input [3:0] p, input [3:0] d);
    begin
        @(negedge clk); assign_valid = 1; call_type = t; pickup = p; dest = d;
        #100; got = acc;
        @(posedge clk); acc_cyc = cyc; #1; assign_valid = 0;
    end
endtask

task chk(input integer i, input integer kind, input [1:0] c, input integer off, input [3:0] fl,
         input [8*60-1:0] msg);
    begin
        if (i >= ev_n) begin
            $display("  missing event %0d (logged %0d)", i, ev_n);
            tb_check(1'b0, msg);
        end else begin
            ok = (ev_kind[i] == kind) && (ev_ct[i] == c) && ((ev_cyc[i] - base) == off) && (ev_floor[i] == fl);
            if (!ok) $display("  ev[%0d] kind=%0d ct=%0d off=%0d floor=%0d, expected kind=%0d ct=%0d off=%0d floor=%0d",
                              i, ev_kind[i], ev_ct[i], ev_cyc[i] - base, ev_floor[i], kind, c, off, fl);
            tb_check(ok, msg);
        end
    end
endtask

initial begin
    #2200;
    // ===== T1: 일반 호출 3층 -> 5층 승차 -> 1층 (U-CAR-1, 2, 8) =====
    reset_car(3);
    tb_check(st === CAR_IDLE && dir === DIR_NONE && actype === CT_NONE && pend === 0 && phase === PH_NONE, "U-CAR-1 idle outputs");
    send(CT_NORMAL, 5, 1); base = acc_cyc;
    tb_check(got === 1, "U-CAR-1 IDLE accepts normal call");
    tb_check(st === CAR_MOVING && dir === DIR_UP && actype === CT_NORMAL, "U-CAR-1 IDLE -> MOVING up");
    tb_check(pend === 9'b000010000 && phase === PH_PICKUP && rem === 1, "pending floor 5, phase PICKUP, remaining 1s");
    wait_edges(3); tb_check_eq(cur, 3, "U-CAR-2 move time: still floor 3 after 3 cycles");
    wait_edges(1); tb_check_eq(cur, 4, "U-CAR-2 move time: floor 4 after exactly 4 cycles");
    wait_edges(5); tb_check(st === CAR_STOPPED && cur == 5 && rem === 2, "STOPPED at 5, remaining 2s");
    wait_edges(60);
    chk(0, K_PK, CT_NORMAL,  8, 5, "U-CAR-2 T1 pickup at 5 (+8)");
    chk(1, K_DP, CT_NORMAL, 16, 5, "U-CAR-2 T1 depart after 2s stop (+16)");
    chk(2, K_DS, CT_NORMAL, 32, 1, "U-CAR-2 T1 destination 1 (+32)");
    chk(3, K_DN, CT_NORMAL, 40, 1, "U-CAR-2 T1 trip_done after ARRIVAL stop (+40)");
    tb_check_eq(ev_n, 4, "T1 event count");
    tb_check(st === CAR_IDLE && pend === 0 && actype === CT_NONE && dir === DIR_NONE, "T1 back to IDLE");

    // ===== T2: 상승 중 추가 호출 (U-CAR-3) =====
    reset_car(1);
    send(CT_NORMAL, 6, 1); base = acc_cyc;
    wait_edges(4); tb_check_eq(cur, 2, "T2 cur = 2");
    send(CT_NORMAL, 4, 1); tb_check(got === 1, "U-CAR-3 UP accepts 4 (> cur)");
    send(CT_NORMAL, 8, 1); tb_check(got === 1, "U-CAR-3 UP accepts 8");
    tb_check(pend === 9'b010101000, "T2 pending = floors 4, 6, 8 (bits 3, 5, 7)");
    wait_edges(2); tb_check_eq(cur, 3, "T2 cur = 3");
    send(CT_NORMAL, 2, 1); tb_check(got === 0, "U-CAR-3 UP rejects 2 (< cur)");
    wait_edges(100);
    // 상승 중에는 4, 6층을 통과하고 최상단 8층에서만 정차, 하강하며 6 -> 4 정차 (O-4 대안)
    chk(0, K_PK, CT_NORMAL, 28, 8, "U-CAR-3 pickup 8 (top, 4 and 6 passed)");
    chk(1, K_DP, CT_NORMAL, 36, 8, "U-CAR-3 depart 8, then descend");
    chk(2, K_PK, CT_NORMAL, 44, 6, "U-CAR-3 pickup 6 on the way down");
    chk(3, K_DP, CT_NORMAL, 52, 6, "U-CAR-3 depart 6");
    chk(4, K_PK, CT_NORMAL, 60, 4, "U-CAR-3 pickup 4 on the way down");
    chk(5, K_DP, CT_NORMAL, 68, 4, "U-CAR-3 depart 4");
    chk(6, K_DS, CT_NORMAL, 80, 1, "U-CAR-3 destination 1 (+80)");
    chk(7, K_DN, CT_NORMAL, 88, 1, "U-CAR-3 trip_done (+88)");
    tb_check_eq(ev_n, 8, "T2 event count");

    // ===== T3: 하강 중 추가 호출 (U-CAR-4) =====
    reset_car(9);
    send(CT_NORMAL, 5, 1); base = acc_cyc;
    tb_check(dir === DIR_DOWN, "T3 moving down");
    wait_edges(4); tb_check_eq(cur, 8, "T3 cur = 8");
    send(CT_NORMAL, 3, 1); tb_check(got === 1, "U-CAR-4 DOWN accepts 3");
    send(CT_NORMAL, 7, 1); tb_check(got === 1, "U-CAR-4 DOWN accepts 7");
    wait_edges(2);
    send(CT_NORMAL, 8, 1); tb_check(got === 0, "U-CAR-4 DOWN rejects 8 (> cur)");
    wait_edges(100);
    chk(0, K_PK, CT_NORMAL,  8, 7, "U-CAR-4 pickup 7");
    chk(1, K_DP, CT_NORMAL, 16, 7, "U-CAR-4 depart 7");
    chk(2, K_PK, CT_NORMAL, 24, 5, "U-CAR-4 pickup 5");
    chk(3, K_DP, CT_NORMAL, 32, 5, "U-CAR-4 depart 5");
    chk(4, K_PK, CT_NORMAL, 40, 3, "U-CAR-4 pickup 3");
    chk(5, K_DP, CT_NORMAL, 48, 3, "U-CAR-4 depart 3");
    chk(6, K_DS, CT_NORMAL, 56, 1, "U-CAR-4 destination 1");
    chk(7, K_DN, CT_NORMAL, 64, 1, "U-CAR-4 trip_done");
    tb_check_eq(ev_n, 8, "T3 event count");

    // ===== T4: 정차 중 추가 호출은 정차 시간을 늘리지 않음 (U-CAR-5) =====
    reset_car(3);
    send(CT_NORMAL, 5, 1); base = acc_cyc;
    wait_edges(9); tb_check(st === CAR_STOPPED && cur == 5, "T4 stopped at 5");
    send(CT_NORMAL, 7, 1); tb_check(got === 1, "U-CAR-5 STOPPED up accepts 7");
    send(CT_NORMAL, 5, 1); tb_check(got === 0, "U-CAR-5 current stop floor rejected");
    wait_edges(100);
    chk(0, K_PK, CT_NORMAL,  8, 5, "U-CAR-5 pickup 5");
    chk(1, K_DP, CT_NORMAL, 16, 5, "U-CAR-5 depart 5 unchanged by extra call");
    chk(2, K_PK, CT_NORMAL, 24, 7, "U-CAR-5 pickup 7");
    chk(3, K_DP, CT_NORMAL, 32, 7, "U-CAR-5 depart 7");
    chk(4, K_DS, CT_NORMAL, 56, 1, "U-CAR-5 destination 1");
    chk(5, K_DN, CT_NORMAL, 64, 1, "U-CAR-5 trip_done");
    tb_check_eq(ev_n, 6, "T4 event count");

    // ===== T5: 현재 층 호출 (U-CAR-6, E-3) =====
    reset_car(5);
    send(CT_NORMAL, 5, 1); base = acc_cyc;
    tb_check(got === 1 && st === CAR_STOPPED && dir === DIR_DOWN, "U-CAR-6 same floor: immediate STOPPED, dir DOWN");
    wait_edges(60);
    chk(0, K_PK, CT_NORMAL,  0, 5, "U-CAR-6 pickup at accept edge");
    chk(1, K_DP, CT_NORMAL,  8, 5, "U-CAR-6 depart after 2s");
    chk(2, K_DS, CT_NORMAL, 24, 1, "U-CAR-6 destination 1");
    chk(3, K_DN, CT_NORMAL, 32, 1, "U-CAR-6 trip_done");
    reset_car(1);
    send(CT_NORMAL, 1, 1); base = acc_cyc;
    wait_edges(30);
    chk(0, K_PK, CT_NORMAL, 0, 1, "U-CAR-6 floor 1 call: pickup");
    chk(1, K_DS, CT_NORMAL, 0, 1, "U-CAR-6 floor 1 call: destination on same edge");
    chk(2, K_DN, CT_NORMAL, 8, 1, "U-CAR-6 floor 1 call: single stop then done");
    tb_check_eq(ev_n, 3, "T5b event count");

    // ===== T6: 외출·귀가 시간과 추가 호출 금지 (U-CAR-2, R-SCH-10) =====
    reset_car(3);
    send(CT_OUTBOUND, 5, 1); base = acc_cyc;
    tb_check(got === 1 && actype === CT_OUTBOUND, "OUTBOUND accepted by idle car");
    send(CT_NORMAL, 4, 1);   tb_check(got === 0, "R-SCH-10 normal call rejected during OUTBOUND");
    send(CT_OUTBOUND, 2, 1); tb_check(got === 0, "special request rejected when busy");
    tb_check(pend === 0, "pending_calls = 0 for special trips");
    wait_edges(70);
    chk(0, K_PK, CT_OUTBOUND,  8, 5, "OUTBOUND pickup at home floor 5");
    chk(1, K_DP, CT_OUTBOUND, 28, 5, "OUTBOUND depart after 5s stop (+28)");
    chk(2, K_DS, CT_OUTBOUND, 44, 1, "OUTBOUND destination 1");
    chk(3, K_DN, CT_OUTBOUND, 52, 1, "OUTBOUND trip_done after 2s");
    tb_check_eq(ev_n, 4, "T6 OUTBOUND event count");
    reset_car(4);
    send(CT_RETURN, 1, 6); base = acc_cyc;
    wait_edges(4 * 3 + 1); tb_check(cur == 1, "RETURN reaches floor 1");
    wait_edges(70);
    chk(0, K_PK, CT_RETURN, 12, 1, "RETURN pickup at 1");
    chk(1, K_DP, CT_RETURN, 20, 1, "RETURN depart after 2s");
    chk(2, K_DS, CT_RETURN, 40, 6, "RETURN destination home 6");
    chk(3, K_DN, CT_RETURN, 48, 6, "RETURN trip_done after 2s");
    tb_check_eq(ev_n, 4, "T6 RETURN event count");

    // ===== T7: 동시 발생 (E-12, E-11) =====
    reset_car(3);
    send(CT_NORMAL, 6, 1); base = acc_cyc;
    wait_edges(3);
    send(CT_NORMAL, 4, 1);                                  // 4층 도착 에지와 같은 사이클
    tb_check(got === 1, "E-12 request for the arriving floor accepted");
    tb_check(st === CAR_MOVING && cur == 4 && pend === 9'b000101000, "E-12 4 passed on the way up (6 above), call kept for the way down");
    wait_edges(80);
    chk(0, K_PK, CT_NORMAL, 12, 6, "E-12 pickup 6 (top)");
    chk(1, K_DP, CT_NORMAL, 20, 6, "E-12 depart 6");
    chk(2, K_PK, CT_NORMAL, 28, 4, "E-12 pickup 4 on the way down");
    chk(3, K_DP, CT_NORMAL, 36, 4, "E-12 depart 4");
    chk(4, K_DS, CT_NORMAL, 48, 1, "E-12 destination 1");
    chk(5, K_DN, CT_NORMAL, 56, 1, "E-12 trip_done");
    reset_car(5);
    send(CT_NORMAL, 5, 1); base = acc_cyc;
    wait_edges(7);
    send(CT_NORMAL, 3, 1);                                  // 정차 종료 에지와 같은 사이클
    tb_check(got === 1, "E-11 request on the stop-end edge accepted");
    wait_edges(60);
    chk(0, K_PK, CT_NORMAL,  0, 5, "E-11 pickup 5");
    chk(1, K_DP, CT_NORMAL,  8, 5, "E-11 depart 5 on the same edge as the request");
    chk(2, K_PK, CT_NORMAL, 16, 3, "E-11 pickup 3");
    chk(3, K_DP, CT_NORMAL, 24, 3, "E-11 depart 3");
    chk(4, K_DS, CT_NORMAL, 32, 1, "E-11 destination 1");
    chk(5, K_DN, CT_NORMAL, 40, 1, "E-11 trip_done");

    // ===== 운행 중 Reset, init_valid는 IDLE에서만 =====
    reset_car(3);
    send(CT_NORMAL, 8, 1);
    wait_edges(5);
    @(negedge clk); init_floor = 9; init_valid = 1; @(posedge clk); #1; init_valid = 0;
    tb_check(cur != 9, "init_valid ignored while not IDLE");
    rst = 1; #1;
    tb_check(st === CAR_IDLE && pend === 0 && actype === CT_NONE && cur == 1, "async reset: IDLE, cur 1, no calls");
    rst = 0;
    tb_finish;
end
endmodule
