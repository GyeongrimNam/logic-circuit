`timescale 1ns / 1ps
// 주기 tick 생성기 (11주차 ONE_SEC 패턴의 일반화)
//   cnt가 DIV-1에 도달한 사이클에 tick = 1 (1클럭), 다음 클럭에 cnt = 0
//   clr = 1 : 다음 클럭에 cnt = 0 (구간 시작 시 재시작용)
// 파생 클럭을 만들지 않고 Clock Enable로 사용합니다.
module tick_gen #(
    parameter DIV = 2,                                  // tick 주기 (클럭 수)
    parameter W   = (DIV > 1) ? $clog2(DIV) : 1         // 카운터 폭
)(
    input  wire clk,
    input  wire rst,
    input  wire clr,
    output wire tick
);
    reg [W-1:0] cnt;

    assign tick = (cnt == DIV - 1);

    always @(posedge clk or posedge rst) begin
        if (rst)                    cnt <= 0;
        else if (clr || tick)       cnt <= 0;
        else                        cnt <= cnt + 1;
    end
endmodule
