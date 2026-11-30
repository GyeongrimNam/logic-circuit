module trigger(clk, rst, d_in, pulse); 

input clk, rst, d_in;   // d_in: 버튼(btn)에서 들어오는 현재 입력 값
output pulse; 

reg s0, s1; 
always @(posedge clk or posedge rst) begin 
    if (rst) begin 
        s0 <= 1'b0; 
        s1 <= 1'b0; 
    end else begin 
        s0 <= d_in;   // s0 = 현재 값 (d_in을 기록)
        s1 <= s0;     // s1 = 이전 값 (한 클럭 전의 s0)
    end 
end 

assign pulse = s0 & ~s1;   // 이전 값(s1) = 0, 현재 값(s0) = 1 일 때만 1 -> 버튼이 막 눌린 순간 (0 -> 1로 바뀜)

endmodule
