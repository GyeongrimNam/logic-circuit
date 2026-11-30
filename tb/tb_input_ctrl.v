`timescale 1ns / 1ps
// input_ctrl 검증: U-IN-1 ~ U-IN-8 (동기화·디바운스, Trigger, DIP, Reset 순서, LFSR)
//   scripts/sim.sh tb/tb_input_ctrl.v
`define TB_TIMEOUT_NS 64'd200_000_000
module tb_input_ctrl;

`include "tb_util.vh"

localparam DB = 3;                 // 축소한 디바운스 사이클
reg         clk = 0;
reg  [11:0] keypad = 0;
reg  [7:0]  dip = 8'b1000_0000;    // DIP 8 ON 상태로 시작 (Reset)
wire        rst, init_valid, sleep_req;
wire [3:0]  home_floor, init_floor_a, init_floor_b;
wire [11:0] key_trigger;

input_ctrl #(.CLK_FREQ(100), .DEBOUNCE_CYCLES(DB), .LFSR_SEED(8'h01)) dut (
    .clk(clk), .keypad(keypad), .dip(dip), .rst(rst), .home_floor(home_floor),
    .init_floor_a(init_floor_a), .init_floor_b(init_floor_b), .init_valid(init_valid),
    .sleep_req(sleep_req), .key_trigger(key_trigger));

always #500 clk = ~clk;

// ---------- 모니터 ----------
integer cyc = 0;
integer pulses [0:11];
integer i;
initial for (i = 0; i < 12; i = i + 1) pulses[i] = 0;
reg prev_rst = 1;
integer iv_count = 0, iv_bad = 0;
always @(posedge clk) begin
    cyc <= cyc + 1;
    for (i = 0; i < 12; i = i + 1) if (key_trigger[i]) pulses[i] = pulses[i] + 1;
    // init_valid: rst가 막 0이 된 사이클에만, 1클럭
    if (init_valid) begin
        iv_count = iv_count + 1;
        if (rst || !prev_rst) iv_bad = iv_bad + 1;
    end
    prev_rst <= rst;
end

// 직전 사이클의 lfsr 값 이력 (저장 에지의 lfsr 복원용)
reg [7:0] hist1 = 0, hist0 = 0;
always @(posedge clk) begin hist1 <= hist0; hist0 <= dut.lfsr; end

task wait_cycles(input integer n); begin repeat (n) @(posedge clk); #1; end endtask

// DIP 1~4 값 v(DIP 1 = MSB)를 쓰고 DIP 8 ON -> OFF
task do_reset(input [3:0] v, input integer off_wait);
    begin
        dip[7] = 1'b1;
        dip[0] = v[3]; dip[1] = v[2]; dip[2] = v[1]; dip[3] = v[0];
        wait_cycles(DB + 8);
        dip[7] = 1'b0;
        wait_cycles(off_wait);
    end
endtask

integer base, p0, k, expect_home, v3, rseed;
initial rseed = 32'h1234;
reg [3:0] vreg;
reg [3:0] exp_a, exp_b, hi, lo;
integer seen [0:255];
integer distinct, n_iter;
reg [7:0] cap;
reg [7:0] lf_start;
integer period, j;

initial begin
    // ---------- 전원 투입: POR ----------
    #1;
    tb_check(rst === 1'b1, "U-IN-5 power-on: rst = 1 at start");
    dip[7] = 1'b0;                          // DIP 8 OFF, DIP 1~4 = 0101 (5층)
    dip[0] = 0; dip[1] = 1; dip[2] = 0; dip[3] = 1;
    wait_cycles(2);
    tb_check_eq(home_floor, 2, "U-IN-5 POR: no store before release (initial 2)");
    wait_cycles(DB + 12);
    tb_check(rst === 1'b0, "U-IN-5 POR: rst released after POR");
    tb_check_eq(home_floor, 5, "U-IN-3 stored DIP value at release (5)");
    tb_check_eq(iv_count, 1, "U-IN-5 init_valid pulsed once");
    tb_check_eq(iv_bad, 0, "U-IN-5 init_valid only right after rst falls");

    // ---------- U-IN-1: 디바운스 ----------
    base = pulses[3];
    keypad[3] = 1; wait_cycles(1); keypad[3] = 0; wait_cycles(1);     // 짧은 글리치
    keypad[3] = 1; wait_cycles(1); keypad[3] = 0; wait_cycles(1);
    keypad[3] = 1; wait_cycles(2); keypad[3] = 0; wait_cycles(DB + 8);
    tb_check_eq(pulses[3] - base, 0, "U-IN-1 glitches shorter than DB produce no pulse");

    // 바운스 후 안정: 한 번만
    base = pulses[3];
    keypad[3] = 1; wait_cycles(2); keypad[3] = 0; wait_cycles(1);
    keypad[3] = 1; wait_cycles(1); keypad[3] = 0; wait_cycles(2);
    p0 = cyc;
    keypad[3] = 1;                         // 이후 안정
    begin : find_pulse
        integer t;
        for (t = 0; t < DB + 10; t = t + 1) begin
            wait_cycles(1);
            if (pulses[3] - base == 1) begin
                tb_check(t >= DB, "U-IN-1 pulse not earlier than DB cycles after stable");
                tb_check(t <= DB + 5, "U-IN-1 pulse within DB + 5 cycles");
                t = DB + 10;
            end
        end
    end
    tb_check_eq(pulses[3] - base, 1, "U-IN-1 bounce then stable gives exactly one pulse");

    // ---------- U-IN-2: Trigger ----------
    wait_cycles(30);                       // 길게 누름 유지
    tb_check_eq(pulses[3] - base, 1, "U-IN-2 held key: still one pulse");
    keypad[3] = 0; wait_cycles(DB + 8);
    tb_check_eq(pulses[3] - base, 1, "U-IN-2 release: no pulse");
    keypad[3] = 1; wait_cycles(DB + 8); keypad[3] = 0; wait_cycles(DB + 8);
    tb_check_eq(pulses[3] - base, 2, "U-IN-2 second press: second pulse");

    // 키 12개 각각이 자기 비트에만 펄스
    for (k = 0; k < 12; k = k + 1) begin
        base = pulses[k];
        keypad = 12'd1 << k; wait_cycles(DB + 8); keypad = 0; wait_cycles(DB + 8);
        tb_check_eq(pulses[k] - base, 1, "U-IN-2 each key maps to its own trigger bit");
    end
    base = 0; for (k = 0; k < 12; k = k + 1) base = base + pulses[k];
    // 12키 x1 + 3번 키 앞선 2회 = 14
    tb_check_eq(base, 14, "U-IN-2 total pulses (no stray pulses)");

    // ---------- U-IN-3: DIP -> home_floor (0~15) ----------
    for (v3 = 0; v3 < 16; v3 = v3 + 1) begin
        vreg = v3;
        do_reset(vreg, DB + 10);
        expect_home = (v3 >= 2 && v3 <= 9) ? v3 : 2;
        tb_check_eq(home_floor, expect_home, "U-IN-3 home_floor from DIP 1~4 (2..9 else 2)");
    end

    // ---------- U-IN-4: 실행 중 DIP 변경 무시 ----------
    do_reset(4'd7, DB + 10);
    dip[0] = 0; dip[1] = 0; dip[2] = 1; dip[3] = 0;   // 2로 변경 시도
    wait_cycles(DB + 10);
    tb_check_eq(home_floor, 7, "U-IN-4 DIP change while running ignored");

    // sleep_req = DIP 5
    dip[4] = 1; wait_cycles(DB + 6);
    tb_check(sleep_req === 1'b1, "DIP 5 -> sleep_req = 1");
    dip[4] = 0; wait_cycles(DB + 6);
    tb_check(sleep_req === 1'b0, "DIP 5 off -> sleep_req = 0");

    // ---------- U-IN-8: Reset 중 키 차단 ----------
    base = 0; for (k = 0; k < 12; k = k + 1) base = base + pulses[k];
    dip[7] = 1; wait_cycles(DB + 6);
    keypad[5] = 1; wait_cycles(DB + 8); keypad[5] = 0; wait_cycles(DB + 8);   // Reset 중 눌렀다 뗌
    keypad[6] = 1; wait_cycles(DB + 8);                                      // 누른 채 Reset 해제
    dip[7] = 0; wait_cycles(DB + 12);
    keypad[6] = 0; wait_cycles(DB + 8);
    p0 = 0; for (k = 0; k < 12; k = k + 1) p0 = p0 + pulses[k];
    tb_check_eq(p0 - base, 0, "U-IN-8 keys pressed during reset produce no trigger");

    // ---------- U-IN-6: LFSR 초기 층, 255개 상태 ----------
    for (k = 0; k < 256; k = k + 1) seen[k] = 0;
    distinct = 0;
    for (n_iter = 0; n_iter < 3000 && distinct < 255; n_iter = n_iter + 1) begin
        // Reset 해제 시점을 조금씩 달리해 모든 LFSR 상태를 순회 (최대 3000회)
        dip[7] = 1; wait_cycles(15);
        dip[7] = 0;
        @(posedge dut.init_valid);        // init_now 에지 다음 사이클
        cap = dut.lfsr;                   // 이 시점 lfsr은 저장 에지에서 1클럭 지남
        wait_cycles(1);
        tb_check(init_floor_a >= 1 && init_floor_a <= 9, "U-IN-6 init_floor_a in 1..9");
        tb_check(init_floor_b >= 1 && init_floor_b <= 9, "U-IN-6 init_floor_b in 1..9");
        tb_check(init_floor_a != init_floor_b, "U-IN-6 A != B");
        // 저장 시점 lfsr = 현재 - 1클럭 전 값을 역으로 구하지 않고, 값 관계만 명세식으로 검사
        // (a = hi%9+1, b = lo%9+1, 같으면 b+1, b가 9면 1)
        begin : chk_formula
            reg [7:0] stored;
            // 저장 에지의 lfsr은 현재 lfsr의 직전 값. 직전 값 복원: 다음 상태 함수의 역이 아니라
            // 모니터가 매 사이클 기록한 이력을 사용
            stored = hist1;
            hi = stored[7:4]; lo = stored[3:0];
            exp_a = (hi % 9) + 1;
            exp_b = (lo % 9) + 1;
            if (exp_a == exp_b) exp_b = (exp_b == 9) ? 1 : exp_b + 1;
            tb_check_eq(init_floor_a, exp_a, "U-IN-6 A from lfsr[7:4]");
            tb_check_eq(init_floor_b, exp_b, "U-IN-6 B from lfsr[3:0], collision -> +1 wrap 9->1");
            if (seen[stored] == 0) begin seen[stored] = 1; distinct = distinct + 1; end
        end
        wait_cycles(DB + 2 + ({$random(rseed)} % 7));   // 고정 시드 난수로 해제 시점을 분산
    end
    tb_check_eq(distinct, 255, "U-IN-6 all 255 nonzero LFSR states covered");
    tb_check_eq(seen[0], 0, "U-IN-6 LFSR state 0 never used");

    // ---------- U-IN-7: LFSR 독립 동작, 주기 255 ----------
    dip[7] = 1; wait_cycles(DB + 8);
    lf_start = dut.lfsr; period = 0;
    begin : count_period
        for (j = 1; j <= 300; j = j + 1) begin
            wait_cycles(1);
            tb_check(dut.lfsr != 8'h00, "U-IN-7 LFSR never reaches 0 (during reset)");
            if (dut.lfsr == lf_start && period == 0) period = j;
        end
    end
    tb_check_eq(period, 255, "U-IN-7 LFSR keeps running during reset, period 255");
    dip[7] = 0; wait_cycles(DB + 10);

    tb_check_eq(iv_bad, 0, "U-IN-5 init_valid never outside the post-reset cycle");
    tb_finish;
end

endmodule
