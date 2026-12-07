`timescale 1ns / 1ps
// sa_func.vh 검증: U-ACC-1 (수락 판정), U-ETA-1 (ETA), 경로·마스크·정차 시간
// 파라미터를 서로 다른 값으로 두어 값이 뒤바뀌는 오류를 검출 (MOVE 2, NORMAL 3, OUT 7, RET 5, ARRIVAL 4)
module tb_sa_func;

`include "tb_util.vh"

localparam NUM_FLOORS = 9, FLOOR_W = 4, TIME_W = 4, ETA_W = 8;
localparam MOVE_TIME = 2, NORMAL_STOP_TIME = 3, OUTBOUND_STOP_TIME = 7,
           RETURN_STOP_TIME = 5, ARRIVAL_STOP_TIME = 4;
`include "sa_defs.vh"
`include "sa_func.vh"

initial begin
    // ---------- 마스크 ----------
    tb_check_eq(bit_of(1), 9'b000000001, "bit_of(1)");
    tb_check_eq(bit_of(9), 9'b100000000, "bit_of(9)");
    tb_check_eq(mask_above(3), 9'b111111000, "mask_above(3): floors 4..9");
    tb_check_eq(mask_above(9), 9'b000000000, "mask_above(9)");
    tb_check_eq(mask_below(4), 9'b000000111, "mask_below(4)");
    tb_check_eq(mask_below(1), 9'b000000000, "mask_below(1)");
    tb_check_eq(popcount(9'b101101001), 5, "popcount");

    // ---------- U-ACC-1: 수락 판정 ----------
    tb_check_eq(can_accept(CAR_IDLE,    CT_NONE,     DIR_NONE, 5, CT_OUTBOUND, 3), 1, "U-ACC-1 OUT idle -> yes");
    tb_check_eq(can_accept(CAR_MOVING,  CT_NORMAL,   DIR_UP,   2, CT_OUTBOUND, 3), 0, "U-ACC-1 OUT moving -> no");
    tb_check_eq(can_accept(CAR_STOPPED, CT_NORMAL,   DIR_DOWN, 5, CT_RETURN,   1), 0, "U-ACC-1 RET stopped -> no");
    tb_check_eq(can_accept(CAR_IDLE,    CT_NONE,     DIR_NONE, 5, CT_NORMAL,   9), 1, "U-ACC-1 NORMAL idle -> yes");
    tb_check_eq(can_accept(CAR_MOVING,  CT_OUTBOUND, DIR_UP,   2, CT_NORMAL,   5), 0, "U-ACC-1 NORMAL, car on OUTBOUND -> no");
    tb_check_eq(can_accept(CAR_STOPPED, CT_RETURN,   DIR_UP,   1, CT_NORMAL,   5), 0, "U-ACC-1 NORMAL, car on RETURN -> no");
    tb_check_eq(can_accept(CAR_MOVING,  CT_NORMAL,   DIR_UP,   3, CT_NORMAL,   4), 1, "U-ACC-1 UP c = cur+1 -> yes");
    tb_check_eq(can_accept(CAR_MOVING,  CT_NORMAL,   DIR_UP,   3, CT_NORMAL,   3), 0, "U-ACC-1 UP c = cur -> no");
    tb_check_eq(can_accept(CAR_MOVING,  CT_NORMAL,   DIR_UP,   3, CT_NORMAL,   2), 0, "U-ACC-1 UP c < cur -> no");
    tb_check_eq(can_accept(CAR_STOPPED, CT_NORMAL,   DIR_UP,   3, CT_NORMAL,   9), 1, "U-ACC-1 UP stopped c > cur -> yes");
    tb_check_eq(can_accept(CAR_MOVING,  CT_NORMAL,   DIR_DOWN, 7, CT_NORMAL,   6), 1, "U-ACC-1 DOWN c = cur-1 -> yes");
    tb_check_eq(can_accept(CAR_MOVING,  CT_NORMAL,   DIR_DOWN, 7, CT_NORMAL,   7), 0, "U-ACC-1 DOWN c = cur -> no");
    tb_check_eq(can_accept(CAR_MOVING,  CT_NORMAL,   DIR_DOWN, 7, CT_NORMAL,   8), 0, "U-ACC-1 DOWN c > cur -> no");
    tb_check_eq(can_accept(CAR_STOPPED, CT_NORMAL,   DIR_NONE, 1, CT_NORMAL,   5), 0, "U-ACC-1 dir NONE busy -> no");
    tb_check_eq(can_accept(CAR_IDLE,    CT_NONE,     DIR_NONE, 1, CT_NONE,     5), 0, "U-ACC-1 request NONE -> no");

    // ---------- U-ETA-1: ETA (MOVE 2, NORMAL 3). 상승 중에는 최상단에서만 정차 (O-4 대안) ----------
    // IDLE
    tb_check_eq(eta_calc(CAR_IDLE,    DIR_NONE, 3, 0, 9'b0,         7),  8, "U-ETA-1 IDLE up 4 floors = 4x2");
    tb_check_eq(eta_calc(CAR_IDLE,    DIR_NONE, 7, 0, 9'b0,         3),  8, "U-ETA-1 IDLE down 4 floors");
    tb_check_eq(eta_calc(CAR_IDLE,    DIR_NONE, 5, 0, 9'b0,         5),  0, "U-ETA-1 IDLE same floor = 0");
    // 상승 중, c가 최상단: 중간 정차 없이 통과
    tb_check_eq(eta_calc(CAR_MOVING,  DIR_UP,   3, 1, 9'b0,         4),  1, "U-ETA-1 MOVING up next floor = remaining");
    tb_check_eq(eta_calc(CAR_MOVING,  DIR_UP,   3, 1, 9'b0,         7),  7, "U-ETA-1 MOVING up rem 1 + 3 floors x2");
    tb_check_eq(eta_calc(CAR_MOVING,  DIR_UP,   3, 1, 9'b000010000, 7),  7, "U-ETA-1 MOVING up, floor 5 passed (no stop), c top");
    tb_check_eq(eta_calc(CAR_MOVING,  DIR_UP,   3, 1, 9'b000111000, 7),  7, "U-ETA-1 MOVING up, floors 4,5,6 passed, c top");
    tb_check_eq(eta_calc(CAR_STOPPED, DIR_UP,   5, 2, 9'b0,         7),  6, "U-ETA-1 STOPPED up rem 2 + 2 floors x2");
    // 상승 중, c가 최상단 아래: 최상단까지 상승, 정차 후 하강하며 c에서 정차
    tb_check_eq(eta_calc(CAR_MOVING,  DIR_UP,   3, 1, 9'b010000100, 7), 14, "U-ETA-1 MOVING up, top 8: 1 + 4x2 + 3 + 1x2");
    tb_check_eq(eta_calc(CAR_MOVING,  DIR_UP,   3, 1, 9'b010000000, 5), 18, "U-ETA-1 MOVING up, top 8, c 5: 1 + 4x2 + 3 + 3x2");
    tb_check_eq(eta_calc(CAR_MOVING,  DIR_UP,   3, 1, 9'b010100000, 5), 21, "U-ETA-1 MOVING up, top 8, c 5, stop at 6 on way down +3");
    tb_check_eq(eta_calc(CAR_STOPPED, DIR_UP,   5, 2, 9'b010000000, 7), 13, "U-ETA-1 STOPPED up, top 8: 2 + 3x2 + 3 + 1x2");
    // 하강 중
    tb_check_eq(eta_calc(CAR_MOVING,  DIR_DOWN, 8, 2, 9'b000100000, 4), 11, "U-ETA-1 MOVING down rem 2 + 3x2 + 1 stop (6)");
    tb_check_eq(eta_calc(CAR_STOPPED, DIR_DOWN, 5, 2, 9'b0,         3),  6, "U-ETA-1 STOPPED down rem 2 + 2 floors x2");
    tb_check_eq(eta_calc(CAR_STOPPED, DIR_DOWN, 5, 2, 9'b000001000, 3),  9, "U-ETA-1 STOPPED down + 1 stop between (4)");

    // ---------- 정차 시간 ----------
    tb_check_eq(stop_time(CT_NORMAL,   1), 3, "stop_time NORMAL pickup");
    tb_check_eq(stop_time(CT_OUTBOUND, 1), 7, "stop_time OUTBOUND pickup");
    tb_check_eq(stop_time(CT_RETURN,   1), 5, "stop_time RETURN pickup");
    tb_check_eq(stop_time(CT_NORMAL,   0), 4, "stop_time NORMAL destination (ARRIVAL)");
    tb_check_eq(stop_time(CT_OUTBOUND, 0), 4, "stop_time OUTBOUND destination (ARRIVAL)");
    tb_check_eq(stop_time(CT_RETURN,   0), 5, "stop_time RETURN destination");

    // ---------- 경로: next_dir (dir, m은 현재 층 제거 후, dest) ----------
    tb_check_eq(next_dir(3, DIR_UP,   9'b000010000, 1), DIR_UP,   "next_dir UP with floor above");
    tb_check_eq(next_dir(5, DIR_UP,   9'b0,         1), DIR_DOWN, "next_dir UP done -> toward dest 1");
    tb_check_eq(next_dir(5, DIR_DOWN, 9'b000000010, 1), DIR_DOWN, "next_dir DOWN with floor below");
    tb_check_eq(next_dir(1, DIR_NONE, 9'b0,         7), DIR_UP,   "next_dir RETURN after pickup -> up");
    tb_check_eq(next_dir(4, DIR_UP,   9'b000000001, 1), DIR_DOWN, "next_dir only below left -> down");
    tb_check_eq(next_dir(1, DIR_NONE, 9'b0,         1), DIR_NONE, "next_dir at dest");

    // ---------- 정차 판정 ----------
    tb_check_eq(is_pickup_stop(9'b000100000, 6, DIR_UP),   1, "is_pickup_stop up, top floor -> yes");
    tb_check_eq(is_pickup_stop(9'b000100000, 5, DIR_UP),   0, "is_pickup_stop not in mask -> no");
    tb_check_eq(is_pickup_stop(9'b010100000, 6, DIR_UP),   0, "is_pickup_stop up, floor above remains -> pass");
    tb_check_eq(is_pickup_stop(9'b010100000, 8, DIR_UP),   1, "is_pickup_stop up, top floor 8 -> yes");
    tb_check_eq(is_pickup_stop(9'b010100000, 6, DIR_DOWN), 1, "is_pickup_stop down -> yes at 6");
    tb_check_eq(is_dest_stop(9'b0,         1, 1), 1, "is_dest_stop empty mask at dest");
    tb_check_eq(is_dest_stop(9'b000100000, 1, 1), 0, "is_dest_stop other pickup left");
    tb_check_eq(is_dest_stop(9'b000000001, 1, 1), 1, "is_dest_stop only own floor");
    tb_check_eq(is_dest_stop(9'b0,         4, 1), 0, "is_dest_stop not dest floor");
    tb_finish;
end
endmodule
