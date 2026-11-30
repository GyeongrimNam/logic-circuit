#!/usr/bin/env bash
# 기본 CI: 전체 개별 Testbench 컴파일·실행 (Icarus Verilog)
#   실패, 컴파일 오류, Timeout이 하나라도 있으면 실패. 나머지 TB도 끝까지 실행
#   미구현 필수 항목은 NOT IMPLEMENTED로 표시만 함

set -o pipefail
cd "$(dirname "$0")/.."
source scripts/ci_lib.sh

for tb in tb/tb_*.v; do
    run_tb "$tb"
done

report_required basic

if print_summary; then
    echo "ALL TESTS PASSED"
else
    exit 1
fi
