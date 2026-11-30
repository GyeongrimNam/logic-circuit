// 공통 Function: 층 Bitmask, 수락 판정, 경로 결정, 정차 시간, ETA
//   (docs/design/scheduling.md 3~5절, architecture.md 5.2절)
// elevator_car와 dispatcher가 같은 Function을 사용하므로 ETA의 경로 규칙과
// 실제 운행 경로 규칙이 일치합니다. module 본문에서 sa_defs.vh 다음에 include.
// 사용하는 module Parameter: NUM_FLOORS, FLOOR_W, TIME_W, ETA_W, MOVE_TIME,
//   NORMAL_STOP_TIME, OUTBOUND_STOP_TIME, RETURN_STOP_TIME, ARRIVAL_STOP_TIME

// 층 f의 Bitmask (비트 f-1)
function [NUM_FLOORS-1:0] bit_of;
    input [FLOOR_W-1:0] f;
    begin
        bit_of = {{(NUM_FLOORS-1){1'b0}}, 1'b1} << (f - 1);
    end
endfunction

// f층보다 높은 층들의 Bitmask
function [NUM_FLOORS-1:0] mask_above;
    input [FLOOR_W-1:0] f;
    begin
        mask_above = {NUM_FLOORS{1'b1}} << f;
    end
endfunction

// f층보다 낮은 층들의 Bitmask
function [NUM_FLOORS-1:0] mask_below;
    input [FLOOR_W-1:0] f;
    begin
        mask_below = ({{(NUM_FLOORS-1){1'b0}}, 1'b1} << (f - 1)) - 1;
    end
endfunction

// 1의 개수
function integer popcount;
    input [NUM_FLOORS-1:0] m;
    integer i;
    begin
        popcount = 0;
        for (i = 0; i < NUM_FLOORS; i = i + 1)
            popcount = popcount + m[i];
    end
endfunction

// 차량이 요청(req, 층 c)을 수락할 수 있는지
//   특수 요청(외출, 귀가): 유휴 차량만 / 일반 호출: 유휴이거나, 일반 운행 중이고 진행 방향의 층
function can_accept;
    input [1:0]         state;
    input [1:0]         ctype;
    input [1:0]         dir;
    input [FLOOR_W-1:0] cur;
    input [1:0]         req;
    input [FLOOR_W-1:0] c;
    begin
        if (req == CT_NONE)           can_accept = 1'b0;
        else if (state == CAR_IDLE)   can_accept = 1'b1;
        else if (req != CT_NORMAL)    can_accept = 1'b0;
        else if (ctype != CT_NORMAL)  can_accept = 1'b0;
        else if (dir == DIR_UP)       can_accept = (c > cur);
        else if (dir == DIR_DOWN)     can_accept = (c < cur);
        else                          can_accept = 1'b0;
    end
endfunction

// 탑승 정차(is_pickup = 1)와 목적지 정차의 정차 시간(초)
function [TIME_W-1:0] stop_time;
    input [1:0] ctype;
    input       is_pickup;
    begin
        if (is_pickup)
            case (ctype)
                CT_OUTBOUND: stop_time = OUTBOUND_STOP_TIME;
                CT_RETURN:   stop_time = RETURN_STOP_TIME;
                default:     stop_time = NORMAL_STOP_TIME;
            endcase
        else
            stop_time = (ctype == CT_RETURN) ? RETURN_STOP_TIME : ARRIVAL_STOP_TIME;
    end
endfunction

// m에 f층이 있는가 (탑승 정차 층)
function is_pickup_stop;
    input [NUM_FLOORS-1:0] m;
    input [FLOOR_W-1:0]    f;
    begin
        is_pickup_stop = ((m & bit_of(f)) != 0);
    end
endfunction

// f층이 목적지 정차인가: 다른 탑승 층이 없고 목적지와 같음
function is_dest_stop;
    input [NUM_FLOORS-1:0] m;
    input [FLOOR_W-1:0]    f;
    input [FLOOR_W-1:0]    dest;
    begin
        is_dest_stop = ((m & ~bit_of(f)) == 0) && (f == dest);
    end
endfunction

// 정차 종료 후 이동 방향. m은 현재 층을 제거한 남은 탑승 층
//   상승 중 위층이 남으면 계속 상승 → 아래층이 남으면 하강 → (위층만 남으면 상승) → 목적지 방향
function [1:0] next_dir;
    input [FLOOR_W-1:0]    cur;
    input [1:0]            dir;
    input [NUM_FLOORS-1:0] m;
    input [FLOOR_W-1:0]    dest;
    reg [NUM_FLOORS-1:0] above, below;
    begin
        above = m & mask_above(cur);
        below = m & mask_below(cur);
        if (dir == DIR_UP && above != 0) next_dir = DIR_UP;
        else if (below != 0)             next_dir = DIR_DOWN;
        else if (above != 0)             next_dir = DIR_UP;
        else if (dest > cur)             next_dir = DIR_UP;
        else if (dest < cur)             next_dir = DIR_DOWN;
        else                             next_dir = DIR_NONE;
    end
endfunction

// 호출 층 c까지의 ETA(초). can_accept가 참인 차량에만 의미가 있음
//   IDLE:    거리 x MOVE_TIME
//   MOVING:  현재 구간 잔여 + (거리 - 1) x MOVE_TIME + 사이 정차 수 x NORMAL_STOP_TIME
//   STOPPED: 현재 정차 잔여 + 거리 x MOVE_TIME + 사이 정차 수 x NORMAL_STOP_TIME
function [ETA_W-1:0] eta_calc;
    input [1:0]            state;
    input [FLOOR_W-1:0]    cur;
    input [TIME_W-1:0]     remaining;
    input [NUM_FLOORS-1:0] m;
    input [FLOOR_W-1:0]    c;
    integer dist, n, t;
    reg [FLOOR_W-1:0] lo, hi;
    begin
        dist = (c > cur) ? (c - cur) : (cur - c);
        lo   = (c > cur) ? cur : c;
        hi   = (c > cur) ? c : cur;
        n    = popcount(m & mask_above(lo) & mask_below(hi));   // cur와 c 사이에 이미 배정된 정차 층
        case (state)
            CAR_MOVING:  t = remaining + (dist - 1) * MOVE_TIME + n * NORMAL_STOP_TIME;
            CAR_STOPPED: t = remaining + dist * MOVE_TIME + n * NORMAL_STOP_TIME;
            default:     t = dist * MOVE_TIME;
        endcase
        if (t > (1 << ETA_W) - 2) t = (1 << ETA_W) - 2;     // 최댓값은 "배정 불가" 전용
        eta_calc = t[ETA_W-1:0];
    end
endfunction
