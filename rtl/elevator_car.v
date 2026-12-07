`timescale 1ns / 1ps
`include "sa_params.vh"
// 엘리베이터 1대: 배정된 호출 관리, Collective Control, 이동·정차 Counter, FSM, 운행 이벤트
//   (docs/design/architecture.md 4.3, 5절). A·B에 같은 모듈을 인스턴스화합니다.
//   상태 IDLE / MOVING / STOPPED, 방향은 dir 변수, 운행 종류는 ctype, 남은 탑승 층은 m(Bitmask)
//   상승 중에는 최상단 탑승 층에서만 정차하고 하강하며 나머지 층에 정차 (O-4 대안, is_pickup_stop)
//   이벤트(pickup/depart/destination/trip_done)는 전이가 일어나는 에지 직전 사이클의 1클럭 조합 신호
module elevator_car #(
    parameter NUM_FLOORS         = `SA_NUM_FLOORS,
    parameter FLOOR_W            = $clog2(NUM_FLOORS + 1),
    parameter CLK_FREQ           = `SA_CLK_FREQ,
    parameter MOVE_TIME          = `SA_MOVE_TIME,
    parameter NORMAL_STOP_TIME   = `SA_NORMAL_STOP_TIME,
    parameter OUTBOUND_STOP_TIME = `SA_OUTBOUND_STOP_TIME,
    parameter RETURN_STOP_TIME   = `SA_RETURN_STOP_TIME,
    parameter ARRIVAL_STOP_TIME  = `SA_ARRIVAL_STOP_TIME,
    parameter TIME_W             = `SA_TIME_W,
    parameter ETA_W              = `SA_ETA_W
)(
    input  wire                    clk,
    input  wire                    rst,
    input  wire [FLOOR_W-1:0]      init_floor,
    input  wire                    init_valid,
    input  wire                    assign_valid,
    input  wire [FLOOR_W-1:0]      pickup_floor,
    input  wire [FLOOR_W-1:0]      destination_floor,
    input  wire [1:0]              call_type,
    output wire [FLOOR_W-1:0]      current_floor,
    output wire [1:0]              state,
    output wire [1:0]              direction,
    output wire [NUM_FLOORS-1:0]   pending_calls,
    output wire [TIME_W-1:0]       remaining_time,
    output wire [1:0]              active_call_type,
    output wire [1:0]              phase,
    output wire                    assign_accept,
    output wire                    pickup_event,
    output wire                    depart_event,
    output wire                    destination_event,
    output wire                    trip_done,
    output wire [1:0]              event_call_type
);
    `include "sa_defs.vh"
    `include "sa_func.vh"

    // ===== 1. 레지스터 =====
    reg [1:0]            st, dir, ctype;
    reg [FLOOR_W-1:0]    cur, dest;
    reg [NUM_FLOORS-1:0] m;                  // 남은 탑승 층 (층 f = 비트 f-1)
    reg [TIME_W-1:0]     sec_cnt;            // 현재 구간 잔여 시간(초)

    // ===== 2. 구간 Counter: 구간 시작(load)부터 정확히 T x CLK_FREQ 클럭 =====
    reg                  load;
    reg [TIME_W-1:0]     load_t;
    wire                 tick;
    tick_gen #(.DIV(CLK_FREQ)) u_sec (.clk(clk), .rst(rst), .clr(load | (st == CAR_IDLE)), .tick(tick));
    wire seg_end = (st != CAR_IDLE) && tick && (sec_cnt == 1);

    // ===== 3. 다음 상태, 이벤트 (조합) =====
    reg [1:0]            n_st, n_dir, n_ctype, ev_ct;
    reg [FLOOR_W-1:0]    n_cur, n_dest, f;
    reg [NUM_FLOORS-1:0] n_m, m_eff;
    reg                  ev_pickup, ev_depart, ev_dest, ev_done;

    wire accept = assign_valid && can_accept(st, ctype, dir, cur, call_type, pickup_floor);

    always @(*) begin
        n_st = st;  n_dir = dir;  n_ctype = ctype;  n_cur = cur;  n_dest = dest;
        ev_ct = ctype;  load = 1'b0;  load_t = MOVE_TIME;  f = cur;
        ev_pickup = 1'b0;  ev_depart = 1'b0;  ev_dest = 1'b0;  ev_done = 1'b0;
        // 수락된 층을 합친 마스크로 정차·방향 판정 (같은 사이클의 구간 종료와 겹쳐도 통과하지 않음)
        m_eff = (accept && st != CAR_IDLE) ? (m | bit_of(pickup_floor)) : m;
        n_m   = m_eff;

        case (st)
            CAR_IDLE: if (accept) begin
                n_m = bit_of(pickup_floor);  n_dest = destination_floor;
                n_ctype = call_type;         ev_ct = call_type;
                load = 1'b1;
                if (pickup_floor == cur) begin          // 현재 층 호출: 즉시 정차
                    n_st = CAR_STOPPED;
                    n_dir = (destination_floor > cur) ? DIR_UP :
                            (destination_floor < cur) ? DIR_DOWN : DIR_NONE;
                    load_t = stop_time(call_type, 1'b1);
                    ev_pickup = 1'b1;
                    ev_dest   = is_dest_stop(n_m, cur, n_dest);
                end else begin
                    n_st = CAR_MOVING;
                    n_dir = (pickup_floor > cur) ? DIR_UP : DIR_DOWN;
                    load_t = MOVE_TIME;
                end
            end

            CAR_MOVING: if (seg_end) begin
                f = (dir == DIR_UP) ? cur + 1'b1 : cur - 1'b1;
                n_cur = f;
                load  = 1'b1;
                if (is_pickup_stop(m_eff, f, dir) || is_dest_stop(m_eff, f, dest)) begin
                    n_st = CAR_STOPPED;
                    load_t = stop_time(ctype, is_pickup_stop(m_eff, f, dir));
                    ev_pickup = is_pickup_stop(m_eff, f, dir);
                    ev_dest   = is_dest_stop(m_eff, f, dest);
                end
            end

            CAR_STOPPED: if (seg_end) begin
                if (is_dest_stop(m_eff, cur, dest)) begin   // 목적지 정차 종료: 운행 끝
                    n_st = CAR_IDLE;  n_m = {NUM_FLOORS{1'b0}};
                    n_ctype = CT_NONE;  n_dir = DIR_NONE;
                    ev_done = 1'b1;
                end else begin                              // 다음 정차 층으로 출발
                    n_st = CAR_MOVING;
                    n_m  = m_eff & ~bit_of(cur);
                    n_dir = next_dir(cur, dir, n_m, dest);
                    load = 1'b1;  load_t = MOVE_TIME;
                    ev_depart = 1'b1;
                end
            end

            default: n_st = CAR_IDLE;
        endcase
    end

    // ===== 4. 상태 레지스터 =====
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            st <= CAR_IDLE;  dir <= DIR_NONE;  ctype <= CT_NONE;
            cur <= 1;  dest <= 1;  m <= 0;  sec_cnt <= 0;
        end else begin
            st <= n_st;  dir <= n_dir;  ctype <= n_ctype;
            dest <= n_dest;  m <= n_m;
            cur <= (init_valid && st == CAR_IDLE) ? init_floor : n_cur;
            if (load)                         sec_cnt <= load_t;
            else if (tick && st != CAR_IDLE)  sec_cnt <= sec_cnt - 1'b1;
        end
    end

    // ===== 5. 출력 =====
    assign current_floor     = cur;
    assign state             = st;
    assign direction         = dir;
    assign pending_calls     = (ctype == CT_NORMAL) ? m : {NUM_FLOORS{1'b0}};   // 일반 운행만 중복 판정에 노출
    assign remaining_time    = (st == CAR_IDLE) ? {TIME_W{1'b0}} : sec_cnt;
    assign active_call_type  = ctype;
    assign phase             = (st == CAR_IDLE) ? PH_NONE : (m != 0) ? PH_PICKUP : PH_DEST;
    assign assign_accept     = accept;
    assign pickup_event      = ev_pickup;
    assign depart_event      = ev_depart;
    assign destination_event = ev_dest;
    assign trip_done         = ev_done;
    assign event_call_type   = ev_ct;
endmodule
