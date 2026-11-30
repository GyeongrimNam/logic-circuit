`timescale 1ns / 1ps
`include "sa_params.vh"
// 집 상태 FSM(무어 머신)과 현관문 제어
//   (docs/design/architecture.md 4.4, 6절)
//   ev_* 입력은 외출·귀가 운행의 이벤트만 합친 신호이고 call_type은 그 운행 종류입니다.
//   별도 현관문 FSM과 Counter 없이 차량의 정차 이벤트를 그대로 사용합니다.
module house_ctrl (
    input  wire       clk,
    input  wire       rst,
    input  wire       sleep_req,
    input  wire       outbound_accept,
    input  wire       return_accept,
    input  wire       pickup_event,
    input  wire       depart_event,
    input  wire       destination_event,
    input  wire       trip_done,
    input  wire [1:0] call_type,
    output reg  [2:0] house_state,
    output reg        door_open,
    output reg        return_ready,
    output wire       outbound_ready
);
    `include "sa_defs.vh"

    wire ev_out = (call_type == CT_OUTBOUND);
    wire ev_ret = (call_type == CT_RETURN);

    // ===== 1. 다음 상태 =====
    reg [2:0] next_state;
    always @(*) begin
        next_state = house_state;
        case (house_state)
            HS_HOME:      if (outbound_accept)               next_state = HS_PREP_OUT;
                          else if (sleep_req && !door_open)  next_state = HS_SLEEP;
            HS_SLEEP:     if (!sleep_req)                    next_state = HS_HOME;
            HS_PREP_OUT:  if (depart_event && ev_out)        next_state = HS_AWAY;
            HS_AWAY:      if (return_accept)                 next_state = HS_RETURNING;
            HS_RETURNING: if (destination_event && ev_ret)   next_state = HS_HOME;
            default:      next_state = HS_HOME;
        endcase
    end

    // ===== 2. 상태 레지스터, 현관문, 귀가 허용 =====
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            house_state  <= HS_HOME;
            door_open    <= 1'b0;
            return_ready <= 1'b0;
        end else begin
            house_state <= next_state;
            if ((pickup_event && ev_out) || (destination_event && ev_ret))
                door_open <= 1'b1;                           // 우리 층 도착: 열림
            else if ((depart_event && ev_out) || (trip_done && ev_ret))
                door_open <= 1'b0;                           // 정차 종료: 닫힘
            if (trip_done && ev_out)       return_ready <= 1'b1;   // 외출 차량 1층 도착 완료
            else if (return_accept)        return_ready <= 1'b0;
        end
    end

    // ===== 3. 출력 =====
    assign outbound_ready = (house_state == HS_HOME) && !door_open && !sleep_req;
endmodule
