// 스마트 아파트 공통 Parameter 기본값 (docs/design/architecture.md 2절)
// 파일 맨 위, module 선언 앞에서 `include "sa_params.vh"
// 모듈 Parameter 기본값으로만 사용하고, 실제 값은 Top에서 전달합니다.
`ifndef SA_PARAMS_VH
`define SA_PARAMS_VH

`define SA_NUM_FLOORS          9
`define SA_NUM_CARS            2
`define SA_CLK_FREQ            1000000   // 1초 사이클 수 (TB에서 축소)
`define SA_MOVE_TIME           1         // 초/층
`define SA_NORMAL_STOP_TIME    2         // 일반 탑승 정차(초)
`define SA_OUTBOUND_STOP_TIME  5         // 외출 우리 층 정차(초)
`define SA_RETURN_STOP_TIME    2         // 귀가 1층 탑승, 우리 층 도착 정차(초)
`define SA_ARRIVAL_STOP_TIME   2         // 일반·외출 1층 하차 정차(초), 미확정 O-1
`define SA_TIME_W              4         // 잔여 시간(초) 폭
`define SA_ETA_W               8         // ETA(초) 폭
`define SA_LFSR_SEED           8'h01     // 0 금지

`endif
