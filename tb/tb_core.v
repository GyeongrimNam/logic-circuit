`timescale 1ns / 1ps
// smart_apartment_core 통합 검증: I-1~7, S-1~8, E-1,10,13, 무작위 스트레스(E-9)
// CLK_FREQ = 8 (1초 = 8클럭), DEBOUNCE_CYCLES = 3. 홈 층은 DIP 1~4 (DIP 1 = MSB)
// 매 사이클 불변식(A-1~A-9)을 감시: 특수 운행 1개, 호출 중복 없음, 수락 1개, 방향 단조,
//   층 범위·이동 단위, 집 상태 정의, 현관문 = 특수 차량의 우리 층 정차, 특수 운행과 집 상태 일치
`define TB_TIMEOUT_NS 64'd600_000_000
module tb_core;

`include "tb_util.vh"
`include "sa_defs.vh"

localparam SEC = 8, DB = 3;
reg clk = 0;
reg [11:0] keypad = 0;
reg [7:0]  dip = 8'b1000_0000;
wire [2:0] hs; wire door; wire [3:0] home; wire [7:0] car_floor; wire [3:0] car_state; wire warning;

smart_apartment_core #(.CLK_FREQ(SEC), .DEBOUNCE_CYCLES(DB)) dut(.clk(clk), .keypad(keypad), .dip(dip),
    .house_state(hs), .door_open(door), .home_floor(home), .car_floor(car_floor),
    .car_state(car_state), .warning(warning));

always #500 clk = ~clk;

wire [1:0] stA = car_state[1:0], stB = car_state[3:2];
wire [3:0] flA = car_floor[3:0], flB = car_floor[7:4];
wire [1:0] ctA = dut.car_ctype_w[1:0], ctB = dut.car_ctype_w[3:2];
wire [1:0] dirA = dut.car_dir_w[1:0], dirB = dut.car_dir_w[3:2];
wire [8:0] pendA = dut.car_pending_w[8:0], pendB = dut.car_pending_w[17:9];
wire [8:0] unass = dut.unassigned_calls;
wire       ret_rdy = dut.return_ready;

integer cyc = 0;
always @(posedge clk) cyc <= cyc + 1;

// ---------- 불변식 모니터 ----------
reg armed = 0;
integer viol = 0, simul_depart = 0, warn_n = 0, age_max = 0;
integer age [0:8];
reg [3:0] pflA = 0, pflB = 0;
reg downA = 0, downB = 0;
integer ii;
initial for (ii = 0; ii < 9; ii = ii + 1) age[ii] = 0;

function integer pc2(input [1:0] v); begin pc2 = v[0] + v[1]; end endfunction
function sp(input [1:0] c); begin sp = (c == CT_OUTBOUND) || (c == CT_RETURN); end endfunction

always @(posedge clk) begin : mon
    if (warning) warn_n = warn_n + 1;
    if (dut.g_car[0].de && dut.g_car[1].de) simul_depart = simul_depart + 1;
    #1;
    if (armed && !dut.rst) begin
        if (sp(ctA) + sp(ctB) > 1) begin viol = viol + 1; $display("A-1 violated @%0d", cyc); end
        if (((unass & pendA) != 0) || ((unass & pendB) != 0) || ((pendA & pendB) != 0)) begin
            viol = viol + 1; $display("A-2 violated @%0d", cyc); end
        if (pc2(dut.car_accept_w) > 1) begin viol = viol + 1; $display("A-3 violated @%0d", cyc); end
        if (downA && dirA == DIR_UP) begin viol = viol + 1; $display("A-5 car A re-ascends @%0d", cyc); end
        if (downB && dirB == DIR_UP) begin viol = viol + 1; $display("A-5 car B re-ascends @%0d", cyc); end
        if (flA < 1 || flA > 9 || flB < 1 || flB > 9 ||
            (flA > pflA ? flA - pflA : pflA - flA) > 1 || (flB > pflB ? flB - pflB : pflB - flB) > 1) begin
            viol = viol + 1; $display("A-6 violated @%0d", cyc); end
        if (hs > HS_SLEEP) begin viol = viol + 1; $display("A-7 violated @%0d", cyc); end
        if ((door === 1'b1) !== ((stA == CAR_STOPPED && flA == home && sp(ctA)) ||
                                 (stB == CAR_STOPPED && flB == home && sp(ctB)))) begin
            viol = viol + 1; $display("A-8 door/stop mismatch @%0d door=%b", cyc, door); end
        if (((ctA == CT_OUTBOUND || ctB == CT_OUTBOUND) && !(hs == HS_PREP_OUT || hs == HS_AWAY)) ||
            ((ctA == CT_RETURN   || ctB == CT_RETURN)   && !(hs == HS_RETURNING || hs == HS_HOME))) begin
            viol = viol + 1; $display("A-9 special trip / house state mismatch @%0d hs=%0d", cyc, hs); end
        // 대기 호출 나이 (Starvation 감시)
        for (ii = 0; ii < 9; ii = ii + 1) begin
            if (unass[ii]) age[ii] = age[ii] + 1; else age[ii] = 0;
            if (age[ii] > age_max) age_max = age[ii];
        end
    end
    downA = (stA == CAR_IDLE) ? 1'b0 : (downA | (ctA == CT_NORMAL && dirA == DIR_DOWN));
    downB = (stB == CAR_IDLE) ? 1'b0 : (downB | (ctB == CT_NORMAL && dirB == DIR_DOWN));
    pflA = flA; pflB = flB;
end

// ---------- 픽업 이벤트 로그 ----------
integer pk_n = 0; integer pk_car [0:31]; integer pk_fl [0:31];
always @(posedge clk) begin : pkmon
    reg a, b;
    a = dut.g_car[0].pe; b = dut.g_car[1].pe;
    if (a | b) begin
        #1;
        if (a) begin pk_car[pk_n] = 0; pk_fl[pk_n] = flA; pk_n = pk_n + 1; end
        if (b) begin pk_car[pk_n] = 1; pk_fl[pk_n] = flB; pk_n = pk_n + 1; end
    end
end

// ---------- I-1 신호 전달 시점 ----------
integer t_key, t_trig, t_un, t_av, t_pd;
reg chain_on = 0;
always @(posedge clk) if (chain_on) begin
    if (dut.key_trigger[4] && t_trig < 0) t_trig = cyc;
    if (unass[4] && t_un < 0) t_un = cyc;
    if (dut.assign_valid && dut.pickup_floor == 5 && t_av < 0) t_av = cyc;
    if ((pendA[4] | pendB[4]) && t_pd < 0) t_pd = cyc;
end

// ---------- 보조 Task ----------
task tick(input integer n); begin repeat (n) @(posedge clk); #1; end endtask

task power_up(input [3:0] hv, input [3:0] fa, input [3:0] fb);
    begin
        armed = 0; keypad = 0;
        dip[0] = hv[3]; dip[1] = hv[2]; dip[2] = hv[1]; dip[3] = hv[0]; dip[4] = 0; dip[7] = 1;
        tick(DB + 10);
        dip[7] = 0;
        @(posedge dut.u_in.init_valid); tick(3);
        dut.g_car[0].u_car.cur = fa;                      // 시험용 초기 층 지정 (IDLE 상태)
        dut.g_car[1].u_car.cur = fb;
        tick(3);
        pflA = flA; pflB = flB; downA = 0; downB = 0;
        for (ii = 0; ii < 9; ii = ii + 1) age[ii] = 0;
        pk_n = 0; armed = 1;
    end
endtask

task key_down(input integer idx); begin keypad[idx] = 1'b1; end endtask
task key_up(input integer idx);   begin keypad[idx] = 1'b0; end endtask
task press_key(input integer idx);
    begin key_down(idx); tick(DB + 6); key_up(idx); tick(DB + 6); end
endtask

task wait_hs(input [2:0] s, input integer maxc, input [8*64-1:0] msg);
    integer i;
    begin
        i = 0;
        while (hs !== s && i < maxc) begin tick(1); i = i + 1; end
        tb_check(hs === s, msg);
    end
endtask
task wait_st(input integer car, input [1:0] s, input integer maxc, input [8*64-1:0] msg);
    integer i; reg [1:0] v;
    begin
        i = 0; v = car ? stB : stA;
        while (v !== s && i < maxc) begin tick(1); i = i + 1; v = car ? stB : stA; end
        tb_check(v === s, msg);
    end
endtask
task wait_at(input integer car, input [3:0] f, input integer maxc, input [8*64-1:0] msg);   // f층에 정차
    integer i; reg ok;
    begin
        i = 0; ok = 0;
        while (!ok && i < maxc) begin
            if (car ? (stB == CAR_STOPPED && flB == f) : (stA == CAR_STOPPED && flA == f)) ok = 1;
            else begin tick(1); i = i + 1; end
        end
        tb_check(ok, msg);
    end
endtask
task count_stop(input integer car, output integer n);
    begin
        n = 0;
        while ((car ? stB : stA) === CAR_STOPPED) begin tick(1); n = n + 1; end
    end
endtask
task wait_idle_all(input integer maxc);
    integer i;
    begin i = 0; while (!(stA === CAR_IDLE && stB === CAR_IDLE && unass === 0) && i < maxc) begin tick(1); i = i + 1; end end
endtask

integer n, d, w0, iter, idx, ok_a, ok_b, sleep_n, prep_n;
integer wait_9;
reg [31:0] seed;

initial begin
    #3000;
    // =============== S-1 외출 전체 (홈 6, A 9층, B 8층) ===============
    power_up(4'd6, 9, 8);
    tb_check(hs === HS_HOME && door === 0 && stA === CAR_IDLE && stB === CAR_IDLE, "S-1 initial HOME, idle cars, door closed");
    tb_check(flA == 9 && flB == 8 && home == 6, "S-1 start floors and home floor");
    press_key(KEY_HASH);
    wait_hs(HS_PREP_OUT, 30, "S-1 '#' -> PREP_OUT");
    tb_check(ctB === CT_OUTBOUND && stA === CAR_IDLE, "I-3 nearest idle car B (ETA 2 < 3) takes OUTBOUND");
    wait_at(1, 6, 200, "S-1 B stops at home floor 6");
    tb_check(door === 1 && hs === HS_PREP_OUT, "I-4 door opens on the stop-start edge");
    count_stop(1, n);
    tb_check_eq(n, 5 * SEC, "S-1 OUTBOUND stop = 5 s");
    tb_check(hs === HS_AWAY && door === 0 && stB === CAR_MOVING, "I-3/I-4 depart: door closes and AWAY on the same edge");
    press_key(KEY_0);
    tb_check(hs === HS_AWAY && stA === CAR_IDLE, "S-1 '0' ignored before return_ready");
    wait_st(1, CAR_IDLE, 300, "S-1 B finishes at floor 1");
    tb_check(flB == 1 && ret_rdy === 1 && hs === HS_AWAY, "S-1 return_ready set after the 1st-floor arrival");

    // =============== S-7 외출 차량의 일반 운행 복귀 ===============
    press_key(3);                                        // '4'층: B(1층, 거리 3) < A(9층, 거리 5)
    tb_check(ctB === CT_NORMAL || ctA === CT_NORMAL, "S-7 normal call accepted");
    tb_check(ctB === CT_NORMAL, "S-7 the outbound car B serves normal calls again");
    wait_st(1, CAR_IDLE, 400, "S-7 B finishes normal trip");
    tb_check(hs === HS_AWAY && ret_rdy === 1, "S-7 normal call did not change house state or return_ready");

    // =============== S-2 귀가 전체 + 귀가 중 취침 요청 ===============
    press_key(KEY_0);
    wait_hs(HS_RETURNING, 30, "S-2 '0' -> RETURNING");
    tb_check(ctB === CT_RETURN && ret_rdy === 0, "S-2 car B (ETA 0 at floor 1) takes RETURN, not reserved");
    dip[4] = 1;                                          // DIP 5 ON: 귀가 중에는 취침 전환 없음
    wait_at(1, 6, 300, "S-2 B arrives at home floor 6");
    tb_check(hs === HS_HOME && door === 1, "S-2 arrival edge: HOME and door open");
    count_stop(1, n);
    tb_check_eq(n, 2 * SEC, "S-2 RETURN stop at home = 2 s");
    tb_check(hs === HS_HOME && door === 0, "U-HS-4 door closed edge: still HOME (no SLEEP while door open)");
    wait_hs(HS_SLEEP, 6, "S-3 door closed + DIP5 on -> SLEEP");

    // =============== S-3 취침 중 입력 ===============
    press_key(KEY_HASH); press_key(KEY_0);
    tb_check(hs === HS_SLEEP && stA === CAR_IDLE && stB === CAR_IDLE, "S-3 '#', '0' ignored in SLEEP");
    press_key(2);                                        // '3'층 일반 호출은 정상 처리 (B 6층 거리 3 < A 9층 6)
    tb_check(ctB === CT_NORMAL && hs === HS_SLEEP, "S-3 normal call served in SLEEP, house unchanged");
    wait_st(1, CAR_IDLE, 400, "S-3 B finishes");
    dip[4] = 0;
    wait_hs(HS_HOME, 12, "S-3 DIP5 off -> HOME");

    // =============== S-4 일반 호출, I-1 신호 전달 ===============
    power_up(4'd6, 2, 9);
    t_key = -1; t_trig = -1; t_un = -1; t_av = -1; t_pd = -1; chain_on = 1;
    t_key = cyc; key_down(4); tick(DB + 6); key_up(4); tick(DB + 6);
    tick(4); chain_on = 0;
    tb_check(t_trig > t_key && t_un > t_trig && t_av > t_un && t_pd > t_av, "I-1 key -> trigger -> unassigned -> request -> pending in order");
    tb_check(t_trig - t_key >= DB && t_trig - t_key <= DB + 8, "I-1 debounce delay between DB and DB + 8");
    tb_check(ctA === CT_NORMAL && ctB === CT_NONE, "S-4 nearer car A (distance 3) takes floor 5");
    wait_idle_all(600);
    tb_check(flA == 1 && hs === HS_HOME && door === 0 && stB === CAR_IDLE, "S-4 A ends at floor 1, house unaffected");

    // =============== S-5 상승 중 추가 호출 ===============
    power_up(4'd6, 2, 1);
    press_key(7);                                        // '8'층: A(거리 6) < B(거리 7)
    tb_check(ctA === CT_NORMAL && dirA === DIR_UP, "S-5 A goes up for floor 8");
    press_key(8);                                        // '9'층: 최상단 위라 상승 중인 A가 추가 수락 (A ETA < B ETA)
    tb_check(pendA[7] === 1'b1 && pendA[8] === 1'b1 && ctB === CT_NONE, "S-5 A took both 8 and 9, B untouched");
    wait_idle_all(800);
    tb_check(pk_n === 2 && pk_car[0] === 0 && pk_fl[0] === 9 && pk_car[1] === 0 && pk_fl[1] === 8, "S-5 stop order 9 (top) then 8 on the way down, by car A");

    // =============== S-8 일반 호출과 외출 동시 입력 ===============
    power_up(4'd6, 9, 8);
    key_down(KEY_HASH); key_down(2); tick(DB + 6); key_up(KEY_HASH); key_up(2); tick(DB + 6);
    tb_check(hs === HS_PREP_OUT && ctB === CT_OUTBOUND, "S-8 '#' wins over simultaneous '3'");
    tb_check(unass === 0 && ctA === CT_NORMAL && pendA[2], "S-8 simultaneous floor 3 assigned to A");

    // =============== E-13 운행 중 Reset ===============
    tick(30);
    power_up(4'd7, 1, 1);
    tb_check(hs === HS_HOME && door === 0 && unass === 0 && stA === CAR_IDLE && stB === CAR_IDLE && home == 7,
             "E-13 reset during OUTBOUND: HOME, door closed, idle cars, new home floor 7");
    tb_check(ctA === CT_NONE && ctB === CT_NONE && ret_rdy === 0, "E-13 no trip, return_ready cleared");

    // =============== E-1 경고음: 유휴 차량 없음 ===============
    power_up(4'd6, 9, 8);
    press_key(4);                                        // '5': B
    press_key(8);                                        // '9': A (9층 즉시 정차)
    tb_check(stA !== CAR_IDLE && stB !== CAR_IDLE, "E-1 both cars busy");
    w0 = warn_n;
    press_key(KEY_HASH);
    tb_check_eq(warn_n - w0, 1, "E-1 '#' with no idle car: exactly one warning");
    tb_check(hs === HS_HOME && ctA !== CT_OUTBOUND && ctB !== CT_OUTBOUND, "E-1 house unchanged, no OUTBOUND");
    wait_idle_all(800);
    press_key(KEY_HASH);
    wait_hs(HS_PREP_OUT, 30, "E-1 retry succeeds when a car is idle");

    // =============== I-6 A(일반)·B(외출) 동시 출발 이벤트 스윕 ===============
    ok_a = 0;
    for (d = 0; d <= 24; d = d + 1) begin
        power_up(4'd6, 9, 7);
        key_down(KEY_HASH); tick(d); key_down(5);      // '#' 직후 d클럭 뒤 '6'층 호출
        tick(DB + 6); key_up(KEY_HASH); key_up(5); tick(160);
        if (hs === HS_AWAY && ctB === CT_NONE) ok_a = ok_a + 1;
    end
    tb_check(simul_depart > 0, "I-6 a same-cycle depart of A (normal) and B (special) occurred during the sweep");
    tb_check_eq(ok_a, 25, "I-6 every sweep run reaches AWAY with consistent state");

    // =============== I-7 외출 요청과 취침 경합 스윕 (취침 우선) ===============
    sleep_n = 0; prep_n = 0;
    for (d = 0; d <= 16; d = d + 1) begin
        power_up(4'd6, 9, 8);
        w0 = warn_n;
        key_down(KEY_HASH); tick(d); dip[4] = 1; tick(DB + 6); key_up(KEY_HASH);
        // # 입력 후 49클럭에 판정. 가장 늦은 SLEEP 진입 이후, 외출 차량의 출발(65클럭) 이전이다.
        tick(40 - d);
        // d=1,2,3은 등록·발행·수락 사이클에 취침 조건이 성립. d=0은 등록 전이다.
        if (d <= 3)
            tb_check(hs === HS_SLEEP && stA === CAR_IDLE && stB === CAR_IDLE &&
                     ctA === CT_NONE && ctB === CT_NONE && warn_n == w0,
                     "I-7 sleep through accept: discard silently, both cars idle");
        else
            tb_check(hs === HS_PREP_OUT && ctA === CT_NONE && ctB === CT_OUTBOUND && warn_n == w0,
                     "I-7 sleep after accept: PREP_OUT with car B outbound");
        if (hs === HS_SLEEP) sleep_n = sleep_n + 1;
        if (hs === HS_PREP_OUT) prep_n = prep_n + 1;
    end
    tb_check(sleep_n > 0 && prep_n > 0, "I-7 sweep covers both outcomes (sleep wins / request wins)");
    $display("I-7 sweep: SLEEP %0d, PREP_OUT %0d", sleep_n, prep_n);

    // =============== I-2 발행 에지에 대상 차량이 호출 층에 도달 ===============
    power_up(4'd6, 9, 1);
    key_down(4); tick(9); key_up(4);                   // t=9에 A가 5층 배정 수락
    tick(8);                                          // t=17에 A가 8층으로 이동
    key_down(6); tick(7);                             // t=24, 7층 등록
    tb_check(flA === 8 && dirA === DIR_DOWN && unass[6] === 1'b1,
             "I-2 floor 7 registered while A is descending from 8");
    tick(1);                                          // t=25, 7층 요청 발행과 A의 7층 통과가 겹침
    tb_check(dut.assign_valid === 1'b1 && dut.assign_car === 0 && dut.pickup_floor === 7 &&
             flA === 7 && dut.car_accept_w === 2'b00,
             "I-2 A crosses floor 7 on issue edge and rejects");
    tick(1); key_up(6);
    tb_check(unass[6] === 1'b1 && pendA[6] === 1'b0 && pendB[6] === 1'b0,
             "I-2 rejected call stays unassigned without duplication");
    tick(1);
    tb_check(dut.assign_valid === 1'b1 && dut.pickup_floor === 7 && dut.car_accept_w === 2'b10,
             "I-2 floor 7 reissued to B with a single accept");
    tick(1);
    tb_check(unass[6] === 1'b0 && pendA[6] === 1'b0 && pendB[6] === 1'b1,
             "I-2 reaccepted call transfers to B exactly once");

    // =============== S-6 하강 중 추가 호출 (U-CAR-4, 키패드 경유) ===============
    power_up(4'd6, 9, 2);
    press_key(1);                                     // B는 2층 탑승 후 1층으로 하강
    pk_n = 0;                                         // 이후 픽업 순서만 확인
    key_down(4); tick(9); key_up(4);
    key_down(2); tick(3); key_down(6);                 // 3층과 7층 수락 에지는 t=18,21
    tick(9); key_up(2); key_up(6);
    tb_check(flA === 8 && pendA === 9'b001010100 && pendB === 0,
             "S-6 descending A accepts floors 3 and 7 in addition to 5");
    tick(4);                                          // A의 7층 정차 시작
    press_key(7);
    tb_check(pendA[7] === 1'b0 && pendB[7] === 1'b1,
             "S-6 floor 8 behind A is assigned to B");
    wait_at(0, 1, 400, "S-6 A stops at destination floor 1");
    wait_idle_all(400);
    tb_check(stA === CAR_IDLE && flA === 1 && pk_n === 4 &&
             pk_car[0] === 0 && pk_fl[0] === 7 && pk_car[1] === 0 && pk_fl[1] === 5 &&
             pk_car[2] === 0 && pk_fl[2] === 3 && pk_car[3] === 1 && pk_fl[3] === 8,
             "S-6 A picks up at 7, 5, 3 and finishes at 1; B serves 8");

    // =============== E-10 9층 head 대기 중 일반 호출, 외출·귀가 반복 ===============
    power_up(4'd6, 9, 8);
    for (iter = 0; iter < 2; iter = iter + 1) begin
        press_key(4);                                 // 5층 수락 후 RR은 6층부터 탐색
        press_key(KEY_HASH);                          // 남은 유휴 차량이 외출
        tb_check(hs === HS_PREP_OUT && stA !== CAR_IDLE && stB !== CAR_IDLE,
                 "E-10 normal and outbound trips occupy both cars");
        key_down(8); tick(7); key_up(8);               // 7번째 에지에 9층 등록
        tb_check(unass === 9'b100000000, "E-10 floor 9 starts as the waiting head");
        fork
            begin
                key_down(1); tick(9); key_up(1);        // 하강 차량이 수락할 수 있는 2층
                tb_check(unass === 9'b100000010, "E-10 lower call waits behind blocked floor 9");
                press_key(2); press_key(3);
            end
            begin
                wait_9 = 0;                           // 9층 등록 에지부터 배정 수락까지 측정
                while (unass[8] === 1'b1 && wait_9 < 9 * 48 * SEC) begin
                    @(posedge clk); #1;
                    wait_9 = wait_9 + 1;
                end
                tb_check(wait_9 > 0 && unass[8] === 1'b0 &&
                         (pendA[8] ^ pendB[8]) === 1'b1 && wait_9 <= 9 * 48 * SEC,
                         "E-10 floor 9 assigned to one car within the starvation bound");
                $display("E-10 run %0d: floor 9 waited %0d clocks", iter + 1, wait_9);
            end
        join
        wait_idle_all(600);
        tb_check(ret_rdy === 1'b1 && hs === HS_AWAY, "E-10 outbound finishes before return");
        press_key(KEY_0);
        tb_check(hs === HS_RETURNING, "E-10 return accepted");
        press_key(7);                                 // 귀가 운행 중 다른 일반 호출
        wait_idle_all(600);
        tb_check(hs === HS_HOME && stA === CAR_IDLE && stB === CAR_IDLE && unass === 0,
                 "E-10 return and concurrent normal traffic finish");
    end

    // =============== E-9 무작위 입력 스트레스 ===============
    seed = 32'hC0FFEE;
    power_up(4'd5, 3, 7);
    for (iter = 0; iter < 700; iter = iter + 1) begin
        idx = {$random(seed)} % 12;
        if (({$random(seed)} % 40) == 0) dip[4] = ~dip[4];
        key_down(idx); tick(DB + 4); key_up(idx);
        tick(DB + 4 + ({$random(seed)} % 24));
    end
    dip[4] = 0;
    w0 = 0;
    while (!(stA === CAR_IDLE && stB === CAR_IDLE && unass === 0) && w0 < 3000) begin tick(1); w0 = w0 + 1; end
    tb_check(stA === CAR_IDLE && stB === CAR_IDLE && unass === 0, "E-9 liveness: all calls served after the input stops");
    $display("stress: max wait of a registered call = %0d cycles (%0d s), bound %0d s", age_max, age_max / SEC, 9 * 48);
    tb_check(age_max <= 9 * 48 * SEC, "E-9 no call waits longer than the Starvation bound (N x 48 s)");
    tb_check(age_max > 0, "E-9 stress registered calls");

    tb_check_eq(viol, 0, "A-1..A-9 invariants held in every scenario");
    tb_finish;
end
endmodule
