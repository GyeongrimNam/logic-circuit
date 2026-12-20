`timescale 1ns / 1ps
// dispatcher 검증: U-DSP-1~7, U-ETA-3, E-1(경고음), E-8(RR wrap), C-6(취침 우선 폐기)
// 차량은 스텁 신호로 제어하고, 수락(assign_accept)은 TB가 직접 줌
`define TB_TIMEOUT_NS 64'd5_000_000
module tb_dispatcher;

`include "tb_util.vh"
`include "sa_defs.vh"

reg clk = 0, rst = 1;
reg [11:0] key = 0;
reg [3:0]  home = 6;
reg        ob_ready = 1, ret_ready = 0;
reg [2:0]  hs = HS_HOME;
reg [7:0]  cfloor = 0;   reg [3:0] cstate = 0, cdir = 0, cctype = 0, cphase = 0;
reg [17:0] cpend = 0;    reg [7:0] crem = 0;
reg [1:0]  accept = 0;
wire av, warn; wire [0:0] acar; wire [3:0] pick, dst; wire [1:0] ctype; wire [8:0] unass;

dispatcher dut(.clk(clk), .rst(rst), .key_trigger(key), .home_floor(home), .outbound_ready(ob_ready),
    .return_ready(ret_ready), .house_state(hs), .car_floor(cfloor), .car_state(cstate), .car_dir(cdir),
    .car_pending(cpend), .car_remaining(crem), .car_call_type(cctype), .car_phase(cphase),
    .assign_accept(accept), .assign_valid(av), .assign_car(acar), .pickup_floor(pick),
    .destination_floor(dst), .call_type(ctype), .warning(warn), .unassigned_calls(unass));

always #500 clk = ~clk;

// 경고음 펄스 수 집계
integer warns = 0;
always @(posedge clk) if (warn) warns = warns + 1;

task tick(input integer n); begin repeat (n) @(posedge clk); #1; end endtask

// 차량 k 설정 (k = 0: A, 1: B)
task set_car(input integer k, input [3:0] fl, input [1:0] s, input [1:0] d, input [8:0] pnd,
             input [3:0] rem, input [1:0] ct);
    begin
        cfloor[k*4 +: 4] = fl;  cstate[k*2 +: 2] = s;  cdir[k*2 +: 2] = d;
        cpend[k*9 +: 9] = pnd;  crem[k*4 +: 4] = rem;  cctype[k*2 +: 2] = ct;
        cphase[k*2 +: 2] = (s == CAR_IDLE) ? PH_NONE : PH_PICKUP;
    end
endtask
task idle_cars(input [3:0] fa, input [3:0] fb);
    begin set_car(0, fa, CAR_IDLE, DIR_NONE, 0, 0, CT_NONE); set_car(1, fb, CAR_IDLE, DIR_NONE, 0, 0, CT_NONE); end
endtask
task busy_cars;   // 둘 다 외출 운행 중(일반·특수 요청 모두 수락 불가)
    begin set_car(0, 4, CAR_MOVING, DIR_UP, 0, 1, CT_OUTBOUND); set_car(1, 5, CAR_MOVING, DIR_UP, 0, 1, CT_OUTBOUND); end
endtask

task press(input [11:0] keys); begin @(negedge clk); key = keys; @(posedge clk); #1; key = 0; end endtask

reg got;
task wait_issue; integer i; begin got = 0; for (i = 0; i < 8 && !got; i = i + 1) begin tick(1); if (av) got = 1; end end endtask

// 발행된 요청을 mask 차량이 수락 (assign_valid가 1인 사이클에 호출)
task do_accept(input [1:0] mask); begin accept = mask; @(posedge clk); #1; accept = 0; end endtask

task expect_req(input integer car, input [3:0] p, input [3:0] d, input [1:0] t, input [8*56-1:0] msg);
    begin
        wait_issue;
        tb_check(got === 1, msg);
        if (got) begin
            tb_check(acar === car && pick === p && dst === d && ctype === t, msg);
            if (!(acar === car && pick === p && dst === d && ctype === t))
                $display("  got car=%0d pick=%0d dest=%0d type=%0d", acar, pick, dst, ctype);
        end
    end
endtask

task no_issue(input integer n, input [8*56-1:0] msg);
    integer i; reg any;
    begin
        any = 0;
        for (i = 0; i < n; i = i + 1) begin tick(1); if (av) any = 1; end
        tb_check(any === 0, msg);
    end
endtask

integer w0;
initial begin
    #2200 rst = 0; tick(2);
    idle_cars(2, 8);

    // ===== U-ETA-3 / 차량 선택: 같은 ETA -> A, 가까운 쪽 =====
    press(12'd1 << 4);                                    // '5': A 거리 3 = B 거리 3
    expect_req(0, 5, 1, CT_NORMAL, "U-ETA-3 equal ETA -> car A");
    tb_check(av === 1, "assign_valid high in the issue cycle");
    do_accept(2'b01);
    tb_check(av === 0, "no new request in the cycle after accept");
    tb_check_eq(unass, 0, "accepted call removed");
    press(12'd1 << 6);                                    // '7': A 거리 5, B 거리 1
    expect_req(1, 7, 1, CT_NORMAL, "ETA: nearer idle car B for floor 7");
    do_accept(2'b10);
    press(12'd1 << 3);                                    // '4': A 2, B 4
    expect_req(0, 4, 1, CT_NORMAL, "ETA: nearer idle car A for floor 4");
    do_accept(2'b01);

    // ===== Collective: 진행 방향 차량이 ETA가 더 짧으면 선택 =====
    set_car(0, 3, CAR_MOVING, DIR_UP, 9'b000100000, 2, CT_NORMAL);   // 3층 상승 중, 6층 대기, 구간 잔여 2초
    set_car(1, 9, CAR_IDLE, DIR_NONE, 0, 0, CT_NONE);
    // 상승 중에는 최상단(6층)에서만 정차하므로 5층 호출은 6층 정차 후 하강하며 처리: A = 2 + 2 + 2 + 1 = 7 > B = 4
    press(12'd1 << 4);
    expect_req(1, 5, 1, CT_NORMAL, "Collective: A (ETA 7, 5 served on the way down) loses to idle B (ETA 4)");
    do_accept(2'b10);
    // 7층은 최상단 위라 중간 정차 없이 도착: A = 2 + (4-1) = 5 < B(1층 대기) = 6
    set_car(0, 3, CAR_MOVING, DIR_UP, 9'b000100000, 2, CT_NORMAL);
    set_car(1, 1, CAR_IDLE, DIR_NONE, 0, 0, CT_NONE);
    press(12'd1 << 6);
    expect_req(0, 7, 1, CT_NORMAL, "Collective: moving car A (ETA 5, floor 6 passed) beats idle B (ETA 6)");
    do_accept(2'b01);
    set_car(0, 3, CAR_MOVING, DIR_UP, 9'b000100000, 2, CT_NORMAL);
    press(12'd1 << 1);                                    // '2': A는 상승 중 아래층이라 수락 불가 -> B(거리 7)
    expect_req(1, 2, 1, CT_NORMAL, "Collective: A cannot take floor below, B takes it");
    do_accept(2'b10);
    idle_cars(2, 8);

    // ===== U-DSP-6: 거절되면 호출 유지, 다시 요청 =====
    press(12'd1 << 3);                                    // '4'
    expect_req(0, 4, 1, CT_NORMAL, "U-DSP-6 request issued");
    do_accept(2'b00);                                     // 차량이 거절
    tb_check_eq(unass, 9'b000001000, "U-DSP-6 refused call stays in bitmask");
    tb_check(av === 0, "U-DSP-6 no request in the cycle after refusal");
    expect_req(0, 4, 1, CT_NORMAL, "U-DSP-6 call re-requested");
    do_accept(2'b01);
    tb_check_eq(unass, 0, "U-DSP-6 cleared after acceptance");

    // ===== U-DSP-4/5: RR Pointer 순환과 wrap-around, 대기 호출은 Strict RR =====
    // 이 시점 Pointer = 4 (직전에 4층 수락). 4 이후 순서: 5 -> 8 -> (wrap) 2
    tb_check_eq(dut.ptr, 4, "RR pointer = 4 before the RR test (after accepting floor 4)");
    busy_cars;
    press(12'd1 << 1); press(12'd1 << 4); press(12'd1 << 7);        // 2, 5, 8층
    tick(2);
    tb_check_eq(unass, 9'b010010010, "U-DSP-4 calls 2, 5, 8 waiting while cars busy");
    no_issue(6, "calls wait (no acceptable car)");
    idle_cars(1, 1);
    expect_req(0, 5, 1, CT_NORMAL, "U-DSP-4 RR from ptr 4: floor 5 first");  do_accept(2'b01);
    tb_check_eq(dut.ptr, 5, "U-DSP-4 pointer after floor 5");
    expect_req(0, 8, 1, CT_NORMAL, "U-DSP-4 RR second: floor 8");            do_accept(2'b01);
    tb_check_eq(dut.ptr, 8, "U-DSP-4 pointer after floor 8");
    expect_req(0, 2, 1, CT_NORMAL, "U-DSP-5 wrap-around: floor 2 after 8");  do_accept(2'b01);
    tb_check_eq(dut.ptr, 2, "U-DSP-5 pointer after floor 2");
    // Pointer = 8에서 1, 3층 대기: 9층을 지나 wrap하여 1 -> 3
    press(12'd1 << 7); expect_req(0, 8, 1, CT_NORMAL, "floor 8 request"); do_accept(2'b01);
    tb_check_eq(dut.ptr, 8, "pointer 8");
    busy_cars;
    press(12'd1 << 0); press(12'd1 << 2);                           // 1, 3층
    tick(2);
    idle_cars(5, 5);
    expect_req(0, 1, 1, CT_NORMAL, "U-DSP-5 wrap past floor 9: floor 1 first"); do_accept(2'b01);
    expect_req(0, 3, 1, CT_NORMAL, "U-DSP-5 floor 3 next");                     do_accept(2'b01);
    press(12'd1 << 8);                                              // 9층 수락 -> Pointer 0으로 wrap
    expect_req(0, 9, 1, CT_NORMAL, "floor 9 request"); do_accept(2'b01);
    tb_check_eq(dut.ptr, 0, "U-DSP-5 pointer wraps to 0 after floor 9");

    // ===== U-DSP-7: 중복 호출 무시 =====
    busy_cars;
    press(12'd1 << 3); tick(2);
    tb_check_eq(unass, 9'b000001000, "U-DSP-7 floor 4 waiting");
    press(12'd1 << 3); tick(2);
    tb_check_eq(unass, 9'b000001000, "U-DSP-7 duplicate of waiting call ignored");
    set_car(0, 2, CAR_MOVING, DIR_UP, 9'b001000000, 1, CT_NORMAL);  // A가 7층 배정 보유
    press(12'd1 << 6); tick(2);
    tb_check_eq(unass, 9'b000001000, "U-DSP-7 duplicate of car-pending floor 7 ignored");
    set_car(1, 3, CAR_STOPPED, DIR_DOWN, 0, 2, CT_NORMAL);          // B가 3층에서 일반 정차 중
    press(12'd1 << 2); tick(2);
    tb_check_eq(unass, 9'b000001000, "U-DSP-7 duplicate of floor being served ignored");
    // 처리가 끝나면 같은 층 호출 다시 가능
    set_car(1, 3, CAR_MOVING, DIR_DOWN, 0, 1, CT_NORMAL);
    press(12'd1 << 2); tick(2);
    tb_check_eq(unass, 9'b000001100, "floor 3 accepted again after service");
    idle_cars(5, 5);
    expect_req(0, 3, 1, CT_NORMAL, "pending waits then RR from ptr"); do_accept(2'b01);
    expect_req(0, 4, 1, CT_NORMAL, "pending floor 4 served"); do_accept(2'b01);

    // ===== U-DSP-3: 무효 입력 =====
    idle_cars(5, 5); ob_ready = 0; ret_ready = 0; hs = HS_SLEEP;
    w0 = warns;
    press(12'd1 << KEY_STAR); press(12'd1 << KEY_HASH); press(12'd1 << KEY_0);
    no_issue(8, "U-DSP-3 '*', invalid '#', invalid '0' produce no request");
    tb_check_eq(unass, 0, "U-DSP-3 no call registered");
    tb_check_eq(warns - w0, 0, "U-DSP-3 no warning for invalid keys");

    // ===== U-DSP-1/2: 특수 요청 우선 배정 및 일반 호출 보존 =====
    ob_ready = 1; ret_ready = 1; hs = HS_AWAY;                      // 둘 다 유효하게 만든 인위적 상태
    press((12'd1 << KEY_0) | (12'd1 << KEY_HASH) | 12'b000010100);  // '0', '#', '3', '5'
    expect_req(0, 1, 6, CT_RETURN, "U-DSP-1 '0' wins over '#' and numbers (RETURN pick 1, dest home)");
    tb_check_eq(unass, 9'b000010100, "U-DSP-1 floors 3 and 5 both queued");
    do_accept(2'b01); ret_ready = 0; hs = HS_HOME;
    tb_check(ctype === CT_RETURN, "call type RETURN");
    expect_req(0, 5, 1, CT_NORMAL, "RR serves retained floor 5"); do_accept(2'b01);
    expect_req(0, 3, 1, CT_NORMAL, "RR wraps to retained floor 3"); do_accept(2'b01);
    press((12'd1 << KEY_HASH) | 12'b000000010);                     // '#', '2'
    expect_req(0, 6, 1, CT_OUTBOUND, "U-DSP-1 '#' wins over number (OUTBOUND pick home, dest 1)");
    do_accept(2'b01); ob_ready = 0; hs = HS_PREP_OUT;
    expect_req(0, 2, 1, CT_NORMAL, "floor 2 retained alongside outbound"); do_accept(2'b01);
    ob_ready = 1; hs = HS_HOME;
    press(12'b001000100);                                           // '3', '7'
    expect_req(0, 3, 1, CT_NORMAL, "U-DSP-1 RR selects floor 3 after floor 2"); do_accept(2'b01);
    tb_check_eq(unass, 9'b001000000, "U-DSP-1 higher floor retained");
    expect_req(0, 7, 1, CT_NORMAL, "floor 7 assigned next"); do_accept(2'b01);
    ret_ready = 0; hs = HS_HOME;
    press((12'd1 << KEY_0) | (12'd1 << 3));                         // 무효 '0' + '4'
    expect_req(0, 4, 1, CT_NORMAL, "U-DSP-2 invalid '0' excluded from priority"); do_accept(2'b01);

    // ===== 특수 요청 차량 선택: ETA, 유휴 차량만 =====
    idle_cars(2, 7);
    press(12'd1 << KEY_HASH);                                       // 외출 pick 6: A 4, B 1
    expect_req(1, 6, 1, CT_OUTBOUND, "OUTBOUND picks nearest idle car B"); do_accept(2'b10);
    ob_ready = 0; tick(3); ob_ready = 1; hs = HS_HOME;
    set_car(1, 7, CAR_MOVING, DIR_DOWN, 0, 1, CT_NORMAL);           // B는 일반 운행 중 -> 특수 요청 불가
    press(12'd1 << KEY_HASH);
    expect_req(0, 6, 1, CT_OUTBOUND, "OUTBOUND only takes idle car (A despite distance)"); do_accept(2'b01);
    ob_ready = 0; tick(3); ob_ready = 1;

    // ===== E-1: 유휴 차량 없음 -> 경고음, 상태 유지, 재요청 가능 =====
    busy_cars; w0 = warns;
    press(12'd1 << KEY_HASH);
    no_issue(6, "E-1 no idle car: no request issued");
    tb_check_eq(warns - w0, 1, "E-1 exactly one warning pulse");
    tb_check_eq(unass, 0, "E-1 nothing queued for special request");
    idle_cars(2, 7);
    press(12'd1 << KEY_HASH);
    expect_req(1, 6, 1, CT_OUTBOUND, "E-1 retry after car becomes idle"); do_accept(2'b10);
    ob_ready = 0; tick(3); ob_ready = 1;
    ret_ready = 1; hs = HS_AWAY; busy_cars; w0 = warns;
    press(12'd1 << KEY_0);
    no_issue(6, "E-1 RETURN: no idle car");
    tb_check_eq(warns - w0, 1, "E-1 RETURN warning once");
    ret_ready = 0; hs = HS_HOME;

    // ===== C-6: 발행 전 / 수락 사이클에 취침(outbound_ready 거짓)이 되면 경고음 없이 폐기 =====
    idle_cars(2, 7); ob_ready = 1; hs = HS_HOME; w0 = warns;
    @(negedge clk); key = 12'd1 << KEY_HASH; @(posedge clk); #1; key = 0;   // 등록
    @(negedge clk); ob_ready = 0;                                           // 발행 직전 취침
    no_issue(6, "C-6 dropped before issue: no request");
    tb_check_eq(warns - w0, 0, "C-6 dropped before issue: no warning");
    ob_ready = 1; tick(2);
    @(negedge clk); key = 12'd1 << KEY_HASH; @(posedge clk); #1; key = 0;
    tick(1);                                                                // 발행됨 (v_r = 1)
    tb_check(av === 1, "C-6 request issued, valid in accept cycle");
    @(negedge clk); ob_ready = 0; #100;
    tb_check(av === 0, "C-6 assign_valid qualified: low when outbound_ready drops in accept cycle");
    @(posedge clk); #1;
    tb_check_eq(warns - w0, 0, "C-6 dropped at accept: no warning");
    tb_check(dut.v_r === 0 && dut.spec_type === CT_NONE, "C-6 request fully discarded");
    ob_ready = 1; tick(2);
    press(12'd1 << KEY_HASH);                                               // 폐기 후 다시 요청 가능
    expect_req(1, 6, 1, CT_OUTBOUND, "request possible again after discard"); do_accept(2'b10);

    // ===== 특수 요청 중복 입력 무시 (special_busy) =====
    ob_ready = 1; hs = HS_HOME; idle_cars(2, 7); tick(3);
    press(12'd1 << KEY_HASH);
    press(12'd1 << KEY_HASH);                                               // 같은 요청 처리 중 재입력
    tb_check(av === 1 && acar === 1 && pick === 6 && ctype === CT_OUTBOUND, "single OUTBOUND request in flight");
    do_accept(2'b10); ob_ready = 0;
    no_issue(6, "no second OUTBOUND request");

    // ===== 비동기 Reset =====
    busy_cars; press(12'd1 << 2); tick(2);
    rst = 1; #1;
    tb_check(unass === 0 && av === 0 && dut.ptr === 0, "async reset clears calls, request, pointer");
    tb_finish;
end
endmodule
