`timescale 1ns / 1ps
`include "sa_params.vh"
// 입력 처리: 동기화, 디바운스, Trigger, Reset 관리, LFSR 초기 층
//   (docs/design/architecture.md 3절, 4.1절)
//   - 이 모듈은 Reset 입력이 없고 선언 초기값으로 시작 (전원 투입 시 rst = 1)
//   - rst: 전원 투입 후 POR_CYCLES 동안, 그리고 DIP 8 ON(디바운스 후) 동안 1
//   - DIP 8 OFF가 확정되는 사이클(init_now)에 home_floor, 초기 층을 저장하고,
//     다음 사이클에 rst = 0, init_valid = 1 (1클럭)
//   - 키 Trigger는 Reset과 무관하게 계속 동작하며 rst, init_valid 사이클만 차단
//     (Reset 중 눌린 채 해제되는 키가 해제 직후 동작하지 않도록 Trigger는 Reset하지 않음)
module input_ctrl #(
    parameter CLK_FREQ        = `SA_CLK_FREQ,
    parameter DEBOUNCE_CYCLES = CLK_FREQ / 100,          // 10ms (미확정 O-11)
    parameter LFSR_SEED       = `SA_LFSR_SEED,           // 0 금지
    parameter NUM_FLOORS      = `SA_NUM_FLOORS,
    parameter FLOOR_W         = $clog2(NUM_FLOORS + 1),
    parameter KEY_ACTIVE_LOW  = 0                        // 1: 키 눌림 = 0 (보드 확인 후 설정)
)(
    input  wire                clk,
    input  wire [11:0]         keypad,
    input  wire [7:0]          dip,
    output wire                rst,
    output wire [FLOOR_W-1:0]  home_floor,
    output wire [FLOOR_W-1:0]  init_floor_a,
    output wire [FLOOR_W-1:0]  init_floor_b,
    output wire                init_valid,
    output wire                sleep_req,
    output wire [11:0]         key_trigger
);
    `include "sa_defs.vh"

    localparam POR_CYCLES = DEBOUNCE_CYCLES + 4;
    localparam PW         = $clog2(POR_CYCLES + 1);

    // ===== 1. 입력 동기화, 디바운스, Trigger (Generate 반복) =====
    wire        key_inv = (KEY_ACTIVE_LOW != 0);
    wire [11:0] key_raw = keypad ^ {12{key_inv}};
    wire [11:0] key_db, key_pulse;
    wire [7:0]  dip_db;

    genvar g;
    generate
        for (g = 0; g < 12; g = g + 1) begin : g_key
            sync_debounce #(.DEBOUNCE_CYCLES(DEBOUNCE_CYCLES)) u_db (
                .clk(clk), .din(key_raw[g]), .dout(key_db[g]));
            trigger u_trg (.clk(clk), .rst(1'b0), .d_in(key_db[g]), .pulse(key_pulse[g]));
        end
        for (g = 0; g < 8; g = g + 1) begin : g_dip
            sync_debounce #(.DEBOUNCE_CYCLES(DEBOUNCE_CYCLES)) u_db (
                .clk(clk), .din(dip[g]), .dout(dip_db[g]));
        end
    endgenerate

    assign sleep_req = dip_db[DIP_SLEEP];

    // ===== 2. Reset 생성 =====
    reg [PW-1:0] por_cnt = 0;          // 전원 투입 후 디바운스가 끝날 때까지 Reset 유지
    always @(posedge clk)
        if (por_cnt != POR_CYCLES) por_cnt <= por_cnt + 1;

    wire rst_next = (por_cnt != POR_CYCLES) || dip_db[DIP_RESET];
    reg  rst_r        = 1'b1;
    reg  init_valid_r = 1'b0;
    wire init_now     = rst_r && !rst_next;     // Reset 해제 직전 사이클

    assign rst        = rst_r;
    assign init_valid = init_valid_r;

    // ===== 3. LFSR: x^8 + x^6 + x^5 + x^4 + 1, Reset과 무관하게 계속 동작 =====
    reg [7:0] lfsr = LFSR_SEED;
    always @(posedge clk)
        lfsr <= {lfsr[6:0], lfsr[7] ^ lfsr[5] ^ lfsr[4] ^ lfsr[3]};

    // ===== 4. 초기값 계산과 저장 (init_now 에지에서만) =====
    wire [3:0]  h      = {dip_db[0], dip_db[1], dip_db[2], dip_db[3]};   // DIP 1 = MSB
    wire [31:0] a_raw  = (lfsr[7:4] % NUM_FLOORS) + 1;
    wire [31:0] b_raw  = (lfsr[3:0] % NUM_FLOORS) + 1;
    wire [31:0] b_fix  = (a_raw != b_raw) ? b_raw : (b_raw == NUM_FLOORS) ? 32'd1 : b_raw + 1;

    reg [FLOOR_W-1:0] home_r = 2, fa_r = 1, fb_r = 2;

    always @(posedge clk) begin
        rst_r        <= rst_next;
        init_valid_r <= init_now;
        if (init_now) begin
            home_r <= (h >= 2 && h <= NUM_FLOORS) ? h : 2;
            fa_r   <= a_raw[FLOOR_W-1:0];
            fb_r   <= b_fix[FLOOR_W-1:0];
        end
    end

    assign home_floor   = home_r;
    assign init_floor_a = fa_r;
    assign init_floor_b = fb_r;

    // ===== 5. 키 Trigger 출력: Reset 중과 init_valid 사이클 차단 =====
    assign key_trigger = key_pulse & ~{12{rst_r | init_valid_r}};
endmodule
