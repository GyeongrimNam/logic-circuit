// 스마트 아파트 공통 인코딩 (docs/design/architecture.md 2절)
// module 본문 안에서 `include "sa_defs.vh" (모듈마다 localparam으로 선언)

// 호출·운행 종류
localparam [1:0] CT_NONE      = 2'd0,
                 CT_NORMAL    = 2'd1,
                 CT_OUTBOUND  = 2'd2,
                 CT_RETURN    = 2'd3;

// 차량 상태
localparam [1:0] CAR_IDLE     = 2'd0,
                 CAR_MOVING   = 2'd1,
                 CAR_STOPPED  = 2'd2;

// 방향
localparam [1:0] DIR_NONE     = 2'd0,
                 DIR_UP       = 2'd1,
                 DIR_DOWN     = 2'd2;

// 운행 단계
localparam [1:0] PH_NONE      = 2'd0,
                 PH_PICKUP    = 2'd1,   // 남은 탑승 층 있음
                 PH_DEST      = 2'd2;   // 목적지로 이동 또는 목적지 정차

// 집 상태
localparam [2:0] HS_HOME      = 3'd0,
                 HS_PREP_OUT  = 3'd1,
                 HS_AWAY      = 3'd2,
                 HS_RETURNING = 3'd3,
                 HS_SLEEP     = 3'd4;

// 키 인덱스 (keypad[11:0])
localparam KEY_1    = 0,                // '1'~'9' = 0~8 (층 - 1)
           KEY_STAR = 9,
           KEY_0    = 10,
           KEY_HASH = 11;

// DIP 인덱스 (dip[7:0], DIP n = dip[n-1])
localparam DIP_FLOOR_MSB = 0,           // DIP 1~4 = 우리 집 층, DIP 1이 MSB
           DIP_SLEEP     = 4,
           DIP_RESET     = 7;
