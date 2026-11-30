`timescale 1ns / 1ps
// 시스템 통합 검증: smart_apartment_core + home_top 연결 (강화 CI 전용)
// 개별 TB(tb_core, tb_home)가 다루는 세부 타이밍은 반복하지 않고,
// 코어 출력이 출력부(피에조, 서보, 스텝, LCD)까지 전달되는 사용자 시나리오만 확인한다.
//   SYS-1 리셋 중 출력 정지, 해제 후 HOME 표시
//   SYS-2 외출: '#' -> 확인음, READY TO GO -> 우리 층 도착 -> 도착음, 문 열림(서보) -> AWAY, 정지·소등
//   SYS-3 귀가: '0' -> COMING HOME -> 우리 층 도착 -> 환영음, 문 열림 -> WELCOME HOME
//   SYS-4 취침: DIP 5 -> SLEEP MODE, 스텝 저속
//   SYS-5 동시 입력: 취침 중 '#'와 층 버튼 동시 입력 -> 상태·소리 변화 없음
//   SYS-6 운행 중 리셋: 출력 정지, 해제 시 DIP 1~4의 새 우리 층을 LCD에 표시
// CLK_FREQ = 10000 (1초 = 10000클럭). 서보 닫힘 7, 열림 15클럭, 스텝 보통 50, 저속 200클럭 간격
`define TB_TIMEOUT_NS 64'd3_000_000_000
module tb_system;

`include "tb_util.vh"
`include "sa_defs.vh"

localparam SEC = 10000;
localparam SERVO_CLOSE = 7, SERVO_OPEN = 15;
localparam STEP_NORMAL = SEC / 200, STEP_SLOW = SEC / 50;

reg clk = 0;
reg [11:0] keypad = 0;
reg [7:0]  dip = 8'b1000_0000;
always #500 clk = ~clk;

// ---------- DUT: 코어와 출력부를 Top과 같은 방식으로 연결 ----------
wire [2:0] hs; wire door; wire [3:0] home; wire [7:0] car_floor; wire [3:0] car_state, car_dir;
wire warning, rst, confirm_ev, arrival_ev, welcome_ev;
wire servo, piezo, lcd_rs, lcd_rw, lcd_e;
wire [3:0] step, led_r, led_g, led_b;
wire [7:0] lcd_data;

smart_apartment_core #(.CLK_FREQ(SEC)) u_core (
    .clk(clk), .keypad(keypad), .dip(dip),
    .house_state(hs), .door_open(door), .home_floor(home), .car_floor(car_floor),
    .car_state(car_state), .warning(warning), .rst(rst),
    .confirm_event(confirm_ev), .arrival_event(arrival_ev), .welcome_event(welcome_ev), .car_dir(car_dir));

home_top #(.CLK_FREQ(SEC)) u_home (
    .clk(clk), .rst(rst), .house_state(hs), .door_open(door), .home_floor(home),
    .warning(warning), .confirm_event(confirm_ev), .arrival_event(arrival_ev), .welcome_event(welcome_ev),
    .servo(servo), .step(step), .led_r(led_r), .led_g(led_g), .led_b(led_b),
    .piezo(piezo), .lcd_rs(lcd_rs), .lcd_rw(lcd_rw), .lcd_e(lcd_e), .lcd_data(lcd_data));

wire [1:0] stA = car_state[1:0], stB = car_state[3:2];
wire [3:0] flA = car_floor[3:0], flB = car_floor[7:4];

// ---------- 관측 모니터 ----------
integer cyc = 0;
integer n_confirm = 0, n_arrival = 0, n_welcome = 0;
integer pz_tog = 0;            // 피에조 반전 횟수
integer servo_hi = 0, servo_w = 0;
integer step_last = 0, step_gap = 0;
reg     piezo_d = 0;
reg [3:0] step_d = 0;
reg       lcd_e_d = 0;
reg [127:0] lcd_sh = 0;        // 수신 중인 16글자
integer     lcd_pos = 0, lcd_row = 0;
reg [127:0] lcd_l1 = 0, lcd_l2 = 0;

always @(posedge clk) begin
    cyc = cyc + 1;
    if (confirm_ev) n_confirm = n_confirm + 1;
    if (arrival_ev) n_arrival = n_arrival + 1;
    if (welcome_ev) n_welcome = n_welcome + 1;
    if (piezo !== piezo_d) pz_tog = pz_tog + 1;
    piezo_d = piezo;
    if (servo === 1'b1) servo_hi = servo_hi + 1;
    else if (servo_hi != 0) begin servo_w = servo_hi; servo_hi = 0; end
    if (step !== step_d) begin step_gap = cyc - step_last; step_last = cyc; end
    step_d = step;
    if (lcd_e_d === 1'b1 && lcd_e === 1'b0) begin              // E 하강 에지에서 바이트 수신
        if (lcd_rs === 1'b0) begin
            if (lcd_data == 8'h80) begin lcd_row = 1; lcd_pos = 0; end
            else if (lcd_data == 8'hC0) begin lcd_row = 2; lcd_pos = 0; end
        end else begin
            lcd_sh = {lcd_sh[119:0], lcd_data};
            lcd_pos = lcd_pos + 1;
            if (lcd_pos == 16) begin
                if (lcd_row == 1) lcd_l1 = lcd_sh;
                if (lcd_row == 2) lcd_l2 = lcd_sh;
                lcd_pos = 0;
            end
        end
    end
    lcd_e_d = lcd_e;
end

// ---------- 보조 Task ----------
task tick(input integer n); begin repeat (n) @(posedge clk); #1; end endtask
task press_key(input integer idx);
    begin keypad[idx] = 1'b1; tick(SEC / 100 + 20); keypad[idx] = 1'b0; tick(SEC / 100 + 20); end
endtask
task set_home(input [3:0] hv);
    begin dip[0] = hv[3]; dip[1] = hv[2]; dip[2] = hv[1]; dip[3] = hv[0]; end
endtask
task wait_hs(input [2:0] s, input integer maxc, input [8*64-1:0] msg);
    integer i;
    begin i = 0; while (hs !== s && i < maxc) begin tick(1); i = i + 1; end tb_check(hs === s, msg); end
endtask
task wait_door(input v, input integer maxc, input [8*64-1:0] msg);
    integer i;
    begin i = 0; while (door !== v && i < maxc) begin tick(1); i = i + 1; end tb_check(door === v, msg); end
endtask
task wait_lcd2(input [127:0] text, input integer maxc, input [8*64-1:0] msg);
    integer i;
    begin i = 0; while (lcd_l2 !== text && i < maxc) begin tick(1); i = i + 1; end tb_check(lcd_l2 === text, msg); end
endtask
task wait_lcd1(input [127:0] text, input integer maxc, input [8*64-1:0] msg);
    integer i;
    begin i = 0; while (lcd_l1 !== text && i < maxc) begin tick(1); i = i + 1; end tb_check(lcd_l1 === text, msg); end
endtask
task expect_tone(input integer maxc, input [8*64-1:0] msg);   // maxc 클럭 안에 피에조가 울리는지
    integer t0;
    begin t0 = pz_tog; tick(maxc); tb_check(pz_tog - t0 >= 4, msg); end
endtask
task wait_quiet;                                              // 재생 중인 소리가 끝날 때까지 대기
    integer t0;
    begin t0 = -1; while (t0 != pz_tog) begin t0 = pz_tog; tick(SEC / 2); end end
endtask

localparam LCD_WAIT = SEC / 10;   // LCD 갱신 주기(50 ms)의 2배

integer t0, tog0, i;

initial begin
    #3000;
    // =============== SYS-1 리셋 중 출력 정지, 해제 후 HOME ===============
    set_home(4'd3); dip[4] = 0; dip[7] = 1;
    tog0 = pz_tog; tick(SEC / 20);
    tb_check(rst === 1'b1, "SYS-1 DIP 8 drives core reset into the output side");
    tb_check(step === 4'b0000 && piezo === 1'b0 && servo === 1'b0 && lcd_e === 1'b0,
             "SYS-1 step, piezo, servo, LCD E held low during reset");
    tb_check(pz_tog == tog0, "SYS-1 no tone during reset");
    dip[7] = 0;
    @(negedge rst); tick(3);
    u_core.g_car[0].u_car.cur = 4'd5;                       // 시험용 초기 층: A 5층, B 9층
    u_core.g_car[1].u_car.cur = 4'd9;
    tick(3);
    tb_check(hs === HS_HOME && home == 3, "SYS-1 HOME with home floor 3 latched from DIP 1~4");
    wait_lcd1("SMART HOME  F:3 ", LCD_WAIT * 4, "SYS-1 LCD line 1 shows the core home floor");
    wait_lcd2("WELCOME HOME    ", LCD_WAIT, "SYS-1 LCD line 2 shows HOME");
    tick(STEP_NORMAL * 3);
    tb_check(step !== 4'b0000 && step_gap == STEP_NORMAL, "SYS-1 step motor runs at normal speed in HOME");
    tb_check(servo_w == SERVO_CLOSE, "SYS-1 door closed: servo pulse = close width");

    // =============== SYS-2 외출 ===============
    t0 = n_confirm;
    press_key(KEY_HASH);
    tb_check(n_confirm == t0 + 1, "SYS-2 '#' accepted: one confirm_event");
    expect_tone(SEC / 20, "SYS-2 confirm tone reaches piezo");
    wait_lcd2("READY TO GO     ", LCD_WAIT, "SYS-2 LCD shows PREP_OUT");
    wait_door(1, SEC * 10, "SYS-2 outbound car opens the door at home floor");
    tick(2);                                                 // 이벤트는 정차 시작 에지 다음 클럭의 1클럭 펄스
    tb_check(n_arrival == 1, "SYS-2 arrival_event once on the home-floor stop");
    tick(SEC / 20);
    tb_check(servo_w == SERVO_OPEN, "SYS-2 door open: servo pulse = open width");
    tb_check(pz_tog > 0, "SYS-2 arrival tone reaches piezo");
    wait_hs(HS_AWAY, SEC * 10, "SYS-2 departure -> AWAY");
    tb_check(door === 0, "SYS-2 door closed on departure");
    tick(SEC / 20);
    tb_check(servo_w == SERVO_CLOSE, "SYS-2 servo back to close width");
    tb_check(step === 4'b0000 && led_r === 4'b0000 && led_g === 4'b0000 && led_b === 4'b0000,
             "SYS-2 AWAY: step stopped, lights off");
    wait_lcd2("AWAY MODE       ", LCD_WAIT, "SYS-2 LCD shows AWAY");

    // =============== SYS-3 귀가 ===============
    i = 0;
    while (!u_core.return_ready && i < SEC * 20) begin tick(1); i = i + 1; end
    tb_check(u_core.return_ready === 1'b1, "SYS-3 return enabled after the outbound car reaches floor 1");
    wait_quiet;
    t0 = n_confirm;
    press_key(KEY_0);
    tb_check(n_confirm == t0 + 1 && hs === HS_RETURNING, "SYS-3 '0' accepted -> RETURNING");
    wait_lcd2("COMING HOME     ", LCD_WAIT, "SYS-3 LCD shows RETURNING");
    tb_check(step === 4'b0000, "SYS-3 RETURNING: step stopped");
    wait_door(1, SEC * 20, "SYS-3 return car opens the door at home floor");
    tick(2);
    tb_check(n_welcome == 1 && hs === HS_HOME, "SYS-3 welcome_event with HOME");
    expect_tone(SEC / 20, "SYS-3 welcome tone reaches piezo");
    tb_check(servo_w == SERVO_OPEN, "SYS-3 door open: servo pulse = open width");
    wait_lcd2("WELCOME HOME    ", LCD_WAIT, "SYS-3 LCD shows HOME");

    // =============== SYS-4 취침 ===============
    wait_door(0, SEC * 10, "SYS-4 door closes after the return stop");
    dip[4] = 1;
    wait_hs(HS_SLEEP, SEC / 10, "SYS-4 DIP 5 -> SLEEP");
    wait_lcd2("SLEEP MODE      ", LCD_WAIT, "SYS-4 LCD shows SLEEP");
    tick(STEP_SLOW * 3);
    tb_check(step !== 4'b0000 && step_gap == STEP_SLOW, "SYS-4 step motor runs at slow speed in SLEEP");

    // =============== SYS-5 취침 중 동시 입력 ===============
    wait_quiet;
    t0 = n_confirm; tog0 = pz_tog;
    keypad[KEY_HASH] = 1'b1; keypad[4] = 1'b1;              // '#'와 '5'를 같은 클럭에 입력
    tick(SEC / 100 + 20);
    keypad[KEY_HASH] = 1'b0; keypad[4] = 1'b0;
    tick(SEC / 5);
    tb_check(hs === HS_SLEEP && n_confirm == t0, "SYS-5 SLEEP ignores '#' pressed with a floor key");
    tb_check(pz_tog == tog0, "SYS-5 no tone for ignored input");

    // =============== SYS-6 운행 중 리셋, 새 우리 층 ===============
    set_home(4'd7); dip[7] = 1;
    tick(SEC / 20);
    tb_check(step === 4'b0000 && piezo === 1'b0 && servo === 1'b0, "SYS-6 outputs stop on reset");
    dip[4] = 0; dip[7] = 0;
    @(negedge rst); tick(3);
    tb_check(hs === HS_HOME && home == 7, "SYS-6 reset release: HOME, new home floor 7");
    wait_lcd1("SMART HOME  F:7 ", LCD_WAIT * 4, "SYS-6 LCD line 1 shows the new home floor");

    tb_finish;
end

endmodule
