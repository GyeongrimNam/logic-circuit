#!/usr/bin/env bash
# CI 공통 함수 (ci_test.sh, ci_strict.sh에서 source)
#   run_tb <tb 파일>      Icarus 컴파일, 실행, 판정. 결과를 RESULTS에 추가
#   report_required <mode> 필수 항목 확인. mode=basic: NOT IMPLEMENTED 표시만, strict: 실패로 집계
#   print_summary          결과 표 출력. 실패가 있으면 1 반환

OUT_DIR=${OUT_DIR:-sim_out/ci}
TB_TIMEOUT=${TB_TIMEOUT:-120}
RESULTS=()
FAIL_COUNT=0
NOT_IMPL=()

mkdir -p "$OUT_DIR"

# GitHub Actions 로그 접기
group_begin() { if [ -n "$GITHUB_ACTIONS" ]; then echo "::group::$1"; else echo "== $1"; fi; }
group_end()   { if [ -n "$GITHUB_ACTIONS" ]; then echo "::endgroup::"; fi; }
gh_error()    { if [ -n "$GITHUB_ACTIONS" ]; then echo "::error::$1"; else echo "ERROR: $1"; fi; }

add_result() {   # <항목> <판정> <비고>
    RESULTS+=("$1|$2|$3")
    case "$2" in
        PASS|NOT_IMPLEMENTED|REPORT) ;;
        *) FAIL_COUNT=$((FAIL_COUNT + 1)); gh_error "$1: $2 $3" ;;
    esac
}

run_tb() {
    local tb="$1" name log vvp rc pass_line
    name=$(basename "$tb" .v)
    log="$OUT_DIR/$name.log"
    vvp="$OUT_DIR/$name.vvp"
    group_begin "TB $name"
    if ! iverilog -g2005 -I rtl/common -I tb/common -s "$name" -o "$vvp" \
            rtl/common/*.v rtl/*.v "$tb" > "$log" 2>&1; then
        cat "$log"; group_end
        add_result "$name" COMPILE_ERROR "log: $log"
        return
    fi
    timeout "${TB_TIMEOUT}s" vvp "$vvp" >> "$log" 2>&1
    rc=$?
    grep -E "CHECK FAILED|TEST (PASSED|FAILED)" "$log" | head -20
    group_end
    pass_line=$(grep -E "TEST PASSED \([1-9][0-9]* checks\)" "$log")
    if [ $rc -eq 124 ]; then
        add_result "$name" TIMEOUT "${TB_TIMEOUT}s 초과"
    elif grep -qE "CHECK FAILED|TEST FAILED" "$log" || [ -z "$pass_line" ]; then
        add_result "$name" FAIL "log: $log"
    else
        add_result "$name" PASS "$(echo "$pass_line" | sed 's/.*(\(.*\))/\1/')"
    fi
}

# 필수 항목 목록: scripts/ci_required.list (종류|대상|설명)
report_required() {
    local mode="$1" kind target desc ok
    while IFS='|' read -r kind target desc; do
        case "$kind" in ''|'#'*) continue ;; esac
        ok=1
        case "$kind" in
            module) grep -qsE "^\s*module\s+$target\b" rtl/*.v || ok=0 ;;
            test)   [ -f "$target" ] || ok=0 ;;
            xdc)    grep -qs "TBD\|미할당" "$target" && ok=0 ;;
        esac
        if [ $ok -eq 0 ]; then
            NOT_IMPL+=("$desc ($target)")
            if [ "$mode" = strict ]; then
                add_result "필수: $desc" MISSING "$target"
            else
                add_result "필수: $desc" NOT_IMPLEMENTED "$target"
            fi
        fi
    done < scripts/ci_required.list
}

print_summary() {
    local r
    echo
    echo "================ CI SUMMARY ================"
    printf '%-40s %-16s %s\n' "항목" "판정" "비고"
    for r in "${RESULTS[@]}"; do
        IFS='|' read -r a b c <<< "$r"
        printf '%-40s %-16s %s\n' "$a" "$b" "$c"
    done
    if [ ${#NOT_IMPL[@]} -gt 0 ]; then
        echo "--- NOT IMPLEMENTED (검증 완료로 집계하지 않음) ---"
        for r in "${NOT_IMPL[@]}"; do echo "  - $r"; done
    fi
    echo "============================================"
    if [ $FAIL_COUNT -gt 0 ]; then
        echo "CI FAILED ($FAIL_COUNT failed)"
        return 1
    fi
    return 0
}
