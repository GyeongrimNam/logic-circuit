`timescale 1ns / 1ps
// 입력 1비트 동기화 + 디바운스
//   2단 레지스터로 동기화한 뒤, 값이 DEBOUNCE_CYCLES 클럭 동안 바뀌지 않아야 출력에 반영
//   출력 변화 지연 = DEBOUNCE_CYCLES + 2 클럭 (±1)
// 전원 투입 직후 값은 선언 초기값(0)으로 시작 (input_ctrl 계열의 예외, AGENTS.md 5절)
module sync_debounce #(
    parameter DEBOUNCE_CYCLES = 2,                                   // 1 이상
    parameter CW = (DEBOUNCE_CYCLES > 1) ? $clog2(DEBOUNCE_CYCLES) : 1
)(
    input  wire clk,
    input  wire din,
    output wire dout
);
    reg s0 = 1'b0, s1 = 1'b0;      // 동기화
    reg q  = 1'b0;                 // 디바운스된 값
    reg [CW-1:0] cnt = 0;          // 새 값이 유지된 클럭 수

    assign dout = q;

    always @(posedge clk) begin
        s0 <= din;
        s1 <= s0;
        if (s1 != q) begin
            if (cnt == DEBOUNCE_CYCLES - 1) begin
                q   <= s1;
                cnt <= 0;
            end else
                cnt <= cnt + 1;
        end else
            cnt <= 0;
    end
endmodule
