#!/usr/bin/env bash
# 강화 CI (main Push, 병합 포함). 기본 CI의 개별 TB는 다시 실행하지 않음
#   1. 필수 항목: 통합 Top, 통합 XDC 핀 할당, 필수 TB가 없으면 실패
#   2. RTL Lint (Verilator): 주요 설계 오류 경고는 실패, 스타일 경고는 보고만
#   3. Top 모듈 컴파일 (Icarus)
#   4. Top 포트와 XDC 핀 대조
#   5. 시스템 통합 테스트 (tb/system/tb_*.v)

set -o pipefail
cd "$(dirname "$0")/.."
source scripts/ci_lib.sh

# Top 모듈과 XDC 대응. 통합 Top이 없으면 1단계에서 MISSING으로 집계
TOPS="home_standalone_top:constraints/home_standalone.xdc smart_apartment_top:constraints/smart_apartment.xdc"

# Lint에서 실패로 처리할 Verilator 경고 (기능에 영향을 주는 설계 오류)
LINT_FATAL="LATCH|NOLATCH|MULTIDRIVEN|COMBDLY|BLKANDNBLK|BLKLOOPINIT|IMPLICIT|PINMISSING|PINNOTFOUND|SELRANGE|UNOPTFLAT|ALWCOMBORDER|INITIALDLY|SYNCASYNCNET|CASEOVERLAP|MULTITOP|WIDTHTRUNC"
VERILATOR=${VERILATOR:-verilator}

# ---------- 1. 필수 항목 ----------
group_begin "필수 항목"
report_required strict
group_end

# ---------- 2. RTL Lint ----------
lint_top() {
    local top="$1" log="$OUT_DIR/lint_$1.log" fatal style
    group_begin "Lint $top"
    "$VERILATOR" --lint-only --default-language 1364-2001 -Wall -Wno-fatal -Irtl/common --top-module "$top" \
        rtl/common/*.v rtl/*.v > "$log" 2>&1
    fatal=$(grep -E "^%(Error|Warning-($LINT_FATAL))" "$log")
    style=$(grep -cE "^%Warning-" "$log")
    [ -n "$fatal" ] && echo "$fatal"
    group_end
    if [ -n "$fatal" ]; then
        add_result "Lint $top" FAIL "주요 위반 $(echo "$fatal" | wc -l)건, log: $log"
    else
        add_result "Lint $top" PASS "스타일 경고 ${style}건 보고만 (log: $log)"
    fi
}
if command -v "$VERILATOR" > /dev/null; then
    for top in smart_apartment_core home_top $(for t in $TOPS; do echo "${t%%:*}"; done); do
        grep -qsE "^\s*module\s+$top\b" rtl/*.v && lint_top "$top"
    done
else
    add_result "Lint" TOOL_MISSING "verilator 없음"
fi

# ---------- 3, 4. Top 컴파일, XDC 대조 ----------
for t in $TOPS; do
    top="${t%%:*}"; xdc="${t#*:}"
    file=$(grep -lE "^\s*module\s+$top\b" rtl/*.v 2>/dev/null | head -1)
    [ -z "$file" ] && continue              # 미구현 Top은 1단계에서 집계
    group_begin "Top $top"
    if iverilog -g2005 -I rtl/common -s "$top" -o "$OUT_DIR/$top.vvp" \
            rtl/common/*.v rtl/*.v > "$OUT_DIR/top_$top.log" 2>&1; then
        add_result "Top 컴파일 $top" PASS ""
    else
        cat "$OUT_DIR/top_$top.log"
        add_result "Top 컴파일 $top" COMPILE_ERROR "log: $OUT_DIR/top_$top.log"
    fi
    if python3 scripts/ci_xdc_check.py "$file" "$top" "$xdc" > "$OUT_DIR/xdc_$top.log" 2>&1; then
        add_result "XDC 대조 $top" PASS "$xdc"
    else
        add_result "XDC 대조 $top" FAIL "log: $OUT_DIR/xdc_$top.log"
    fi
    cat "$OUT_DIR/xdc_$top.log"
    group_end
done

# ---------- 5. 시스템 통합 테스트 ----------
TB_TIMEOUT=600
for tb in tb/system/tb_*.v; do
    [ -f "$tb" ] && run_tb "$tb"
done

print_summary || exit 1
echo "FINAL VALIDATION PASSED"
