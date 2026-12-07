`timescale 1ns / 1ps
`include "sa_params.vh"
// 호출 관리와 배정: 유효 입력 필터, Priority Encoder, 미배정 호출 Bitmask, Round Robin, ETA, Handshake
//   (docs/design/scheduling.md, architecture.md 4.2)
//   - 요청은 한 번에 1개: 발행 사이클(v_r = 1)에 차량이 수락하면 확정, 거절이면 호출 유지
//   - 외출·귀가 요청은 발행 전과 수락 사이클 모두 유효 조건을 다시 확인하고, 무효면 경고음 없이 폐기
//     (취침 우선, 승인 결정 C-1, C-6)
module dispatcher #(
    parameter NUM_FLOORS         = `SA_NUM_FLOORS,
    parameter FLOOR_W            = $clog2(NUM_FLOORS + 1),
    parameter NUM_CARS           = `SA_NUM_CARS,
    parameter CAR_W              = (NUM_CARS > 1) ? $clog2(NUM_CARS) : 1,
    parameter MOVE_TIME          = `SA_MOVE_TIME,
    parameter NORMAL_STOP_TIME   = `SA_NORMAL_STOP_TIME,
    parameter OUTBOUND_STOP_TIME = `SA_OUTBOUND_STOP_TIME,
    parameter RETURN_STOP_TIME   = `SA_RETURN_STOP_TIME,
    parameter ARRIVAL_STOP_TIME  = `SA_ARRIVAL_STOP_TIME,
    parameter TIME_W             = `SA_TIME_W,
    parameter ETA_W              = `SA_ETA_W
)(
    input  wire                          clk,
    input  wire                          rst,
    input  wire [11:0]                   key_trigger,
    input  wire [FLOOR_W-1:0]            home_floor,
    input  wire                          outbound_ready,
    input  wire                          return_ready,
    input  wire [2:0]                    house_state,
    input  wire [NUM_CARS*FLOOR_W-1:0]   car_floor,
    input  wire [NUM_CARS*2-1:0]         car_state,
    input  wire [NUM_CARS*2-1:0]         car_dir,         // 수락 판정(can_accept)에 사용
    input  wire [NUM_CARS*NUM_FLOORS-1:0] car_pending,
    input  wire [NUM_CARS*TIME_W-1:0]    car_remaining,
    input  wire [NUM_CARS*2-1:0]         car_call_type,
    input  wire [NUM_CARS*2-1:0]         car_phase,       // 현재 규칙에서 미사용
    input  wire [NUM_CARS-1:0]           assign_accept,
    output wire                          assign_valid,
    output wire [CAR_W-1:0]              assign_car,
    output wire [FLOOR_W-1:0]            pickup_floor,
    output wire [FLOOR_W-1:0]            destination_floor,
    output wire [1:0]                    call_type,
    output wire                          warning,
    output wire [NUM_FLOORS-1:0]         unassigned_calls
);
    `include "sa_defs.vh"
    `include "sa_func.vh"

    // ===== 1. 레지스터 =====
    reg [NUM_FLOORS-1:0] unassigned;                 // 미배정 일반 호출 (비트 i = (i+1)층)
    reg [FLOOR_W-1:0]    ptr;                        // Round Robin Pointer (비트 번호)
    reg [1:0]            spec_type;                  // 대기 중인 외출·귀가 요청
    reg                  v_r, warn_r;                // 발행된 요청, 경고음
    reg [CAR_W-1:0]      car_r;
    reg [FLOOR_W-1:0]    pick_r, dest_r;
    reg [1:0]            type_r;

    // ===== 2. 요청 유효 조건 =====
    wire ok_out = outbound_ready;
    wire ok_ret = return_ready && (house_state == HS_AWAY);
    wire spec_ok = (spec_type == CT_OUTBOUND) ? ok_out : ok_ret;
    wire cur_ok  = (type_r == CT_OUTBOUND) ? ok_out : (type_r == CT_RETURN) ? ok_ret : 1'b1;

    assign assign_valid      = v_r && cur_ok;        // 수락 사이클에 한 번 더 확인한 값
    assign assign_car        = car_r;
    assign pickup_floor      = pick_r;
    assign destination_floor = dest_r;
    assign call_type         = type_r;
    assign warning           = warn_r;
    assign unassigned_calls  = unassigned;

    // ===== 3. 키 유효 필터 + Priority Encoder (0 > # > 일반 낮은 층) =====
    wire special_busy = (spec_type != CT_NONE) || (v_r && type_r != CT_NORMAL);

    reg [NUM_FLOORS-1:0] dup;                        // 이미 처리 중인 층
    integer kd;
    always @(*) begin
        dup = unassigned;
        for (kd = 0; kd < NUM_CARS; kd = kd + 1) begin
            dup = dup | car_pending[kd*NUM_FLOORS +: NUM_FLOORS];
            if (car_state[kd*2 +: 2] == CAR_STOPPED && car_call_type[kd*2 +: 2] == CT_NORMAL)
                dup = dup | bit_of(car_floor[kd*FLOOR_W +: FLOOR_W]);
        end
    end

    wire                  k_ret  = key_trigger[KEY_0] && ok_ret && !special_busy;
    wire                  k_out  = key_trigger[KEY_HASH] && ok_out && !special_busy;
    wire [NUM_FLOORS-1:0] k_norm = key_trigger[NUM_FLOORS-1:0] & ~dup;

    reg [FLOOR_W-1:0] k_floor;                       // k_norm 중 가장 낮은 층 (1부터)
    integer kf;
    always @(*) begin
        k_floor = 0;
        for (kf = NUM_FLOORS - 1; kf >= 0; kf = kf - 1)
            if (k_norm[kf]) k_floor = kf[FLOOR_W-1:0] + 1'b1;
    end

    // ===== 4. Round Robin: Pointer부터 순환하며 처음 1인 비트 =====
    reg               head_found;
    reg [FLOOR_W-1:0] head_floor;                    // 1부터
    integer           idx, kh;
    always @(*) begin
        head_found = 1'b0;  head_floor = 0;
        for (kh = 0; kh < NUM_FLOORS; kh = kh + 1) begin
            idx = ptr + kh;
            if (idx >= NUM_FLOORS) idx = idx - NUM_FLOORS;
            if (!head_found && unassigned[idx]) begin
                head_found = 1'b1;  head_floor = idx[FLOOR_W-1:0] + 1'b1;
            end
        end
    end

    // ===== 5. 발행할 요청 선택, 차량 선택 (A, B에 같은 Function, ETA 최소, 같으면 낮은 번호) =====
    reg               rq_have;
    reg [1:0]         rq_type;
    reg [FLOOR_W-1:0] rq_pick, rq_dest;
    always @(*) begin
        rq_have = 1'b0;  rq_type = CT_NONE;  rq_pick = 0;  rq_dest = 0;
        if (spec_type != CT_NONE) begin              // 특수 요청 우선
            rq_have = 1'b1;  rq_type = spec_type;
            rq_pick = (spec_type == CT_OUTBOUND) ? home_floor : 1;
            rq_dest = (spec_type == CT_OUTBOUND) ? 1 : home_floor;
        end else if (head_found) begin               // Strict RR: head만 시도
            rq_have = 1'b1;  rq_type = CT_NORMAL;
            rq_pick = head_floor;  rq_dest = 1;
        end
    end

    reg               best_ok;
    reg [CAR_W-1:0]   best_car;
    reg [ETA_W-1:0]   best_eta, eta_k;
    integer kb;
    always @(*) begin
        best_ok = 1'b0;  best_car = 0;  best_eta = 0;
        for (kb = 0; kb < NUM_CARS; kb = kb + 1) begin
            eta_k = eta_calc(car_state[kb*2 +: 2], car_dir[kb*2 +: 2], car_floor[kb*FLOOR_W +: FLOOR_W],
                             car_remaining[kb*TIME_W +: TIME_W],
                             car_pending[kb*NUM_FLOORS +: NUM_FLOORS], rq_pick);
            if (rq_have && can_accept(car_state[kb*2 +: 2], car_call_type[kb*2 +: 2],
                                      car_dir[kb*2 +: 2], car_floor[kb*FLOOR_W +: FLOOR_W],
                                      rq_type, rq_pick)
                && (!best_ok || eta_k < best_eta)) begin
                best_ok = 1'b1;  best_car = kb[CAR_W-1:0];  best_eta = eta_k;
            end
        end
    end

    // ===== 6. 상태 갱신 =====
    reg [NUM_FLOORS-1:0] un_n;
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            unassigned <= 0;  ptr <= 0;  spec_type <= CT_NONE;
            v_r <= 1'b0;  warn_r <= 1'b0;  car_r <= 0;
            pick_r <= 0;  dest_r <= 0;  type_r <= CT_NONE;
        end else begin
            warn_r <= 1'b0;
            un_n = unassigned;

            if (v_r) begin                           // 수락 사이클: 결과 처리
                v_r <= 1'b0;
                if (|assign_accept) begin
                    if (type_r == CT_NORMAL) begin
                        un_n[pick_r - 1] = 1'b0;     // 수락되었을 때만 호출 제거, Pointer 갱신
                        ptr <= (pick_r == NUM_FLOORS) ? 0 : pick_r;
                    end
                end else if (type_r != CT_NORMAL && cur_ok)
                    warn_r <= 1'b1;                  // 수락되어야 하는 특수 요청의 거절 (발생 불가, TB에서 검출)
            end else begin                           // 발행 사이클
                if (spec_type != CT_NONE) begin
                    spec_type <= CT_NONE;
                    if (spec_ok) begin
                        if (best_ok) begin
                            v_r <= 1'b1;  car_r <= best_car;  type_r <= rq_type;
                            pick_r <= rq_pick;  dest_r <= rq_dest;
                        end else
                            warn_r <= 1'b1;          // 유휴 차량 없음: 경고음
                    end                              // 무효(취침 등): 경고음 없이 폐기
                end else if (rq_have && best_ok) begin
                    v_r <= 1'b1;  car_r <= best_car;  type_r <= rq_type;
                    pick_r <= rq_pick;  dest_r <= rq_dest;
                end
            end

            // 키 입력 등록 (유효한 키 1개)
            if (k_ret)               spec_type <= CT_RETURN;
            else if (k_out)          spec_type <= CT_OUTBOUND;
            else if (k_norm != 0)    un_n[k_floor - 1] = 1'b1;

            unassigned <= un_n;
        end
    end
endmodule
