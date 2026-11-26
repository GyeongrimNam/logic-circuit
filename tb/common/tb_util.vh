// TB 공통 판정 유틸리티. TB 모듈 본문 안에서 `include "tb_util.vh"
//
//   tb_check(cond, "msg")            cond가 1이 아니면(X 포함) 오류
//   tb_check_eq(actual, exp, "msg")  값 비교, 실패 시 두 값 출력 (32비트까지)
//   tb_finish                        TEST PASSED / TEST FAILED 출력 후 $finish
//
// Watchdog: TB_TIMEOUT_NS(시뮬레이션 시간) 초과 시 실패 처리.
//   include 앞에서 `define TB_TIMEOUT_NS <값> 으로 변경
// 판정 문구는 scripts/sim.sh가 사용하므로 바꾸지 않습니다.

`ifndef TB_TIMEOUT_NS
`define TB_TIMEOUT_NS 1000000000
`endif

integer tb_errors = 0;
integer tb_checks = 0;

task tb_check(input cond, input [8*96-1:0] msg);
    begin
        tb_checks = tb_checks + 1;
        if (cond !== 1'b1) begin
            tb_errors = tb_errors + 1;
            $display("[%0d ns] CHECK FAILED: %0s", $time, msg);
        end
    end
endtask

task tb_check_eq(input [31:0] actual, input [31:0] expected, input [8*96-1:0] msg);
    begin
        tb_checks = tb_checks + 1;
        if (actual !== expected) begin
            tb_errors = tb_errors + 1;
            $display("[%0d ns] CHECK FAILED: %0s (actual=%0d expected=%0d)", $time, msg, actual, expected);
        end
    end
endtask

task tb_finish;
    begin
        if (tb_errors == 0 && tb_checks > 0)
            $display("TEST PASSED (%0d checks)", tb_checks);
        else
            $display("TEST FAILED (%0d errors / %0d checks)", tb_errors, tb_checks);
        $finish;
    end
endtask

initial begin
    #(`TB_TIMEOUT_NS);
    $display("TEST FAILED (watchdog: %0d ns)", `TB_TIMEOUT_NS);
    $finish;
end
