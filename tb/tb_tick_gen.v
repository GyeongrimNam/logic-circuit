`timescale 1ns / 1ps
// U-TICK-1: tick_gen 검증. DIV=7 (축소), clr 동작, 실제 1MHz 1초 간격(DIV=1,000,000)
//   scripts/sim.sh tb/tb_tick_gen.v
`define TB_TIMEOUT_NS 64'd5_000_000_000
module tb_tick_gen;

`include "tb_util.vh"

reg clk = 0, rst = 1, clr = 0;
wire tick_small, tick_real;

tick_gen #(.DIV(7))       dut_small(.clk(clk), .rst(rst), .clr(clr), .tick(tick_small));
tick_gen #(.DIV(1000000)) dut_real (.clk(clk), .rst(rst), .clr(1'b0), .tick(tick_real));

always #500 clk = ~clk;   // 1MHz

integer cyc = 0;
integer last_small = -1, gap_small = 0, n_small = 0, bad_gap = 0;
integer last_real = -1, gap_real = 0, n_real = 0;

always @(posedge clk) begin
    if (!rst) begin
        cyc <= cyc + 1;
        if (tick_small) begin
            if (last_small >= 0 && (cyc - last_small) != 7) bad_gap = bad_gap + 1;
            last_small = cyc; n_small = n_small + 1;
        end
        if (tick_real) begin
            if (last_real >= 0) gap_real = cyc - last_real;
            last_real = cyc; n_real = n_real + 1;
        end
    end
end

integer i, first_tick_at;
initial begin
    #2500 rst = 0;
    // 축소 DIV=7: 간격이 항상 7사이클
    repeat (50) @(posedge clk);
    tb_check(n_small >= 6, "U-TICK-1 small: ticks generated");
    tb_check_eq(bad_gap, 0, "U-TICK-1 small: every gap = 7 cycles");

    // clr: 카운터가 즉시 0으로 돌아가 다음 tick까지 7사이클
    @(negedge clk); clr = 1; @(negedge clk); clr = 0;
    first_tick_at = -1;
    for (i = 0; i < 20; i = i + 1) begin
        @(posedge clk); #1;
        if (tick_small && first_tick_at < 0) first_tick_at = i;
    end
    // clr 에지 직후가 사이클 1(cnt=0)이고 tick은 사이클 7(cnt=6).
    // 표본은 clr 해제 후 첫 posedge(i=0)가 사이클 2 시작이므로 사이클 7 = i=5
    tb_check_eq(first_tick_at, 5, "U-TICK-1 clr: tick is 7th cycle after clear edge");

    // 비동기 리셋: tick 카운터가 0으로
    rst = 1; #10; tb_check(tick_small === 1'b0, "U-TICK-1 reset: tick low");
    rst = 0;

    // 실제 1MHz 1초 간격 (두 번째 tick까지 대기)
    wait (n_real >= 2);
    tb_check_eq(gap_real, 1000000, "U-TICK-1 real: tick interval = 1,000,000 cycles");
    tb_finish;
end

endmodule
