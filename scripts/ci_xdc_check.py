#!/usr/bin/env python3
"""Top 모듈 포트와 XDC 핀 할당 대조.

사용: ci_xdc_check.py <top.v> <top 모듈 이름> <xdc>
실패(종료 코드 1):
  - 핀이 할당되지 않은 Top 포트 비트
  - Top에 없는 포트에 대한 핀 할당
  - 같은 PACKAGE_PIN을 두 포트 이상에 할당
  - IOSTANDARD 누락
  - 명령 뒤 줄 끝 주석에 ';' 없음 (Tcl에서 '#'은 명령 첫머리에서만 주석이며,
    `... ## 설명`은 set_property 인자로 해석되어 핀이 적용되지 않음. `...; ## 설명`으로 작성)
  - clk 포트에 create_clock 없음
"""
import re
import sys


def top_ports(path, top):
    src = open(path, encoding="utf-8").read()
    src = re.sub(r"//.*", "", src)
    src = re.sub(r"/\*.*?\*/", "", src, flags=re.S)
    m = re.search(r"\bmodule\s+%s\b(.*?)\);" % re.escape(top), src, re.S)
    if not m:
        sys.exit("모듈 %s를 %s에서 찾지 못함" % (top, path))
    header = m.group(1)
    # parameter 목록 #( ... ) 제거 후 포트 목록만 사용
    header = re.sub(r"^\s*#\s*\(.*?\)\s*\(", "(", header, flags=re.S)
    bits = []
    for decl in re.finditer(
            r"\b(input|output|inout)\s+(?:wire|reg)?\s*(?:\[(\d+)\s*:\s*(\d+)\])?\s*([\w\s,]+?)(?=,\s*(?:input|output|inout)\b|\s*$)",
            header, re.S):
        msb, lsb = decl.group(2), decl.group(3)
        for name in [n.strip() for n in decl.group(4).split(",") if n.strip()]:
            if msb is None:
                bits.append(name)
            else:
                lo, hi = sorted((int(msb), int(lsb)))
                bits.extend("%s[%d]" % (name, i) for i in range(lo, hi + 1))
    return bits


def xdc_pins(path):
    pins, errors, clocks = {}, [], set()
    for no, line in enumerate(open(path, encoding="utf-8"), 1):
        code, hash_mark, _ = line.partition("#")
        line = code.strip()
        if not line:
            continue
        if hash_mark and not line.endswith(";"):
            errors.append("%s:%d 줄 끝 주석 앞에 ';' 없음 (';#'으로 작성)" % (path, no))
        port = re.search(r"get_ports\s+\{?\s*(\w+(?:\[\d+\])?)", line)
        if not port:
            continue
        name = port.group(1)
        if line.startswith("create_clock"):
            clocks.add(name)
            continue
        pin = re.search(r"PACKAGE_PIN\s+(\w+)", line)
        if pin:
            pins.setdefault(name, []).append(pin.group(1))
            if "IOSTANDARD" not in line:
                errors.append("%s:%d IOSTANDARD 누락 (%s)" % (path, no, name))
    return pins, errors, clocks


def main():
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    vpath, top, xdc = sys.argv[1:]
    bits = top_ports(vpath, top)
    pins, errors, clocks = xdc_pins(xdc)
    for b in bits:
        if b not in pins:
            errors.append("핀 미할당 포트: %s" % b)
    for name in pins:
        if name not in bits:
            errors.append("Top에 없는 포트의 핀 할당: %s" % name)
    used = {}
    for name, plist in pins.items():
        for p in plist:
            used.setdefault(p, []).append(name)
    for p, names in used.items():
        if len(names) > 1:
            errors.append("PACKAGE_PIN %s 중복: %s" % (p, ", ".join(names)))
    if "clk" in bits and "clk" not in clocks:
        errors.append("clk 포트에 create_clock 없음")
    print("%s ↔ %s: 포트 비트 %d개, 핀 할당 %d개" % (top, xdc, len(bits), len(pins)))
    for e in errors:
        print("  " + e)
    sys.exit(1 if errors else 0)


if __name__ == "__main__":
    main()
