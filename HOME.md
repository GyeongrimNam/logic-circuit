# 스마트홈 출력부 (home_top)

## 1. 개요와 범위

스마트 아파트 텀프로젝트 중 **스마트홈 출력부**. 핵심 제어부 `smart_apartment_core`가 판단한 집 상태·문 명령·알림 이벤트를 받아 서보모터, 스텝모터, Full Color LED, 피에조, Text LCD를 구동한다.

- 집 상태 FSM과 현관문 열림/닫힘 판단은 핵심 제어부의 [house_ctrl.v](rtl/house_ctrl.v)가 담당한다. 출력부는 그 결과를 따르기만 한다.
- 출력부가 직접 판단하는 것은 소리 선택(동시 이벤트 우선순위, 취침 켜짐/꺼짐 확인음)뿐이다.
- 통합 Top `smart_apartment_top`과 FND 구동부 `fnd_display`도 이 문서 범위다 (11절).
- 키패드·DIP 입력 처리, 배정, 엘리베이터 FSM, LFSR는 범위 밖(엘리베이터 파트). 통합 XDC 핀 할당은 팀원 담당.
- 보드: Combo II-DLD, xc7s75fgga484-1, Vivado 2020.1, 클럭 1 MHz. 출력부 RTL은 Verilog-2001 문법만 사용.

## 2. 모듈 구조와 파일

```
smart_apartment_core (팀원)                    home_top
 ├ house_state[2:0] ─────────────┬──────────▶ room_light ──▶ led_r/g/b[3:0]
 │                               ├──────────▶ power_step ──▶ step[3:0]
 │                               ├──────────▶ lcd_text  ──▶ lcd_rs/rw/e, lcd_data[7:0]
 │                               └──────────▶ buzzer    ──▶ piezo
 ├ home_floor[3:0] ─────────────────────────▶ lcd_text
 ├ door_open ───────────────────────────────▶ door_servo ──▶ servo
 ├ warning / confirm_event /
 │ arrival_event / welcome_event ───────────▶ buzzer
 └ rst ─────────────────────────────────────▶ 모든 클럭 모듈 (비동기 리셋)
```

| 파일 | 역할 |
| --- | --- |
| [rtl/home_top.v](rtl/home_top.v) | 출력부 최상위. 하위 모듈 연결과 모든 시간 parameter를 하위로 전달. 통합 시 이 모듈 하나만 연결 |
| [rtl/door_servo.v](rtl/door_servo.v) | `door_open`에 따라 0도/90도 서보 PWM 생성 |
| [rtl/power_step.v](rtl/power_step.v) | 집 상태에 따라 스텝모터 보통/저속/정지 |
| [rtl/room_light.v](rtl/room_light.v) | 집 상태에 따라 Full Color LED 비트 패턴 (조합 회로) |
| [rtl/buzzer.v](rtl/buzzer.v) | 이벤트 → 소리 선택, 최대 4칸 순서표 재생, 사각파 생성 |
| [rtl/lcd_text.v](rtl/lcd_text.v) | HD44780 8비트 초기화와 32글자 주기 갱신 |
| [rtl/home_standalone_top.v](rtl/home_standalone_top.v) | 보드 단독 테스트용 래퍼. 버튼·DIP를 동기화·디바운스·에지 검출해 home_top 입력으로 연결 |
| [tb/tb_home.v](tb/tb_home.v) | home_top 자동 판정 Testbench |
| [rtl/smart_apartment_top.v](rtl/smart_apartment_top.v) | 보드 통합 Top. 코어, home_top, fnd_display 연결 (11절) |
| [rtl/fnd_display.v](rtl/fnd_display.v) | 8자리 FND 스캔(승강기 A·B 층), 1자리 FND(우리 집 층) |
| [rtl/seg7_decode.v](rtl/seg7_decode.v) | 숫자 0~9 → 7세그먼트 패턴 (조합 회로) |
| [tb/tb_smart_apartment_top.v](tb/tb_smart_apartment_top.v) | 통합 Top 배선과 FND 자동 판정 Testbench |
| [constraints/smart_apartment.xdc](constraints/smart_apartment.xdc) | 통합 Top 핀. 스텝모터·피에조·LCD 핀 추가 |
| [constraints/home_standalone.xdc](constraints/home_standalone.xdc) | `home_standalone_top` 전용 핀 |

## 3. 핵심 제어부와의 인터페이스 (home_top 포트)

계약 원문은 [INTERFACE.md](INTERFACE.md). 모든 입력은 같은 `clk`에 동기.

| 신호 | 방향 | 형태 | 의미 | 발생 시점 |
| --- | --- | --- | --- | --- |
| `clk` | 입력 | 클럭 | 1 MHz 시스템 클럭 | 항상 |
| `rst` | 입력 | 레벨, active-high | 공용 Reset. 출력부는 비동기 Reset으로 사용 | 전원 투입 직후와 DIP 8 ON 동안 |
| `house_state[2:0]` | 입력 | 레벨 | 집 상태 (4절 인코딩) | 전이 에지에 갱신 |
| `door_open` | 입력 | 레벨 | 현관문 목표 상태. 1 = 열림 | 외출 승강기 우리 층 정차 시작 시 1, 1층으로 출발 시 0. 귀가 승강기 우리 층 도착 시 1, 정차 종료(기본 2초) 시 0 |
| `home_floor[3:0]` | 입력 | 레벨 | 우리 집 층 2~9 | 리셋 해제 시 저장 |
| `confirm_event` | 입력 | 1클럭 펄스 | 외출(#) 또는 귀가(0) 배정 수락 | 수락 에지 직후 |
| `warning` | 입력 | 1클럭 펄스 | 외출·귀가 요청 배정 실패 | 실패 처리 에지 직후 |
| `arrival_event` | 입력 | 1클럭 펄스 | 외출 승강기가 우리 층 탑승 정차 시작 | 정차 시작 에지 직후. 이미 우리 층이면 `confirm_event`와 같은 클럭 |
| `welcome_event` | 입력 | 1클럭 펄스 | 귀가 승강기가 우리 층 하차 정차 시작 | `house_state`가 HOME이 되는 에지와 같은 클럭 |
| `servo` | 출력 | PWM | 서보 제어 | |
| `step[3:0]` | 출력 | 레벨 | 스텝모터 `{A, B, /A, /B}` | |
| `led_r[3:0]`, `led_g[3:0]`, `led_b[3:0]` | 출력 | 레벨 | Full Color LED 1~4번 (`[0]` = 1번) | |
| `piezo` | 출력 | 사각파 | 피에조 | |
| `lcd_rs`, `lcd_rw`, `lcd_e`, `lcd_data[7:0]` | 출력 | 레벨 | Text LCD. `lcd_rw`는 항상 0 | |

통합 Top(`smart_apartment_top`)에서는 코어 출력 이름을 그대로 home_top 같은 이름의 포트에 연결하면 된다.

## 4. 집 상태 FSM (참고: 핵심 제어부 house_ctrl)

출력부는 FSM을 갖지 않는다. 아래는 출력부가 따르는 house_ctrl의 동작 요약이다.

| 인코딩 | 이름 | 의미 |
| --- | --- | --- |
| `3'd0` | `HS_HOME` | 재실 |
| `3'd1` | `HS_PREP_OUT` | 외출 준비 |
| `3'd2` | `HS_AWAY` | 외출 |
| `3'd3` | `HS_RETURNING` | 귀가 중 |
| `3'd4` | `HS_SLEEP` | 취침 |
| `3'd5~7` | 미사용 | 출력부는 소등·정지·LCD 2행 공백으로 처리 |

| 현재 | 조건 | 다음 |
| --- | --- | --- |
| HOME | # 배정 수락 | PREP_OUT |
| HOME | DIP 5 ON, 문 닫힘 | SLEEP |
| PREP_OUT | 외출 승강기 우리 층에서 출발 | AWAY |
| AWAY | 0 배정 수락 | RETURNING |
| RETURNING | 귀가 승강기 우리 층 도착 | HOME |
| SLEEP | DIP 5 OFF | HOME |

인코딩 소스는 [sa_defs.vh](rtl/common/sa_defs.vh). 출력부도 이 파일을 include해서 같은 이름을 쓴다.

## 5. 상태별 출력과 소리

| 상태 | 현관문(서보) | 조명 R/G/B | 스텝모터 | LCD 2행 |
| --- | --- | --- | --- | --- |
| HOME | `door_open` 따름 | `1111/1111/1111` 밝은 흰색 | 보통 200 step/s | `WELCOME HOME` |
| PREP_OUT | `door_open` 따름 | `1111/1111/1111` | 보통 200 step/s | `READY TO GO` |
| AWAY | `door_open` 따름 | `0000/0000/0000` 소등 | 정지 `0000` | `AWAY MODE` |
| RETURNING | `door_open` 따름 | `0000/0000/0000` | 정지 `0000` | `COMING HOME` |
| SLEEP | `door_open` 따름 | `0001/0001/0000` 어두운 주황 | 저속 50 step/s | `SLEEP MODE` |
| 리셋 중 | 닫힘 (펄스 없음) | HOME 기준(흰색) | 정지 `0000` | 출력 없음, 해제 후 재초기화 |

LCD 1행은 항상 `SMART HOME  F:n ` (n = `home_floor`). 모든 문구는 16칸 공백 패딩.

스텝 패턴은 `1000 → 0100 → 0010 → 0001` 반복 (A → B → /A → /B, 한 방향).

| 소리 | 시작 조건 | 내용 | 총 길이 |
| --- | --- | --- | --- |
| 확인음 | `confirm_event`, 또는 `house_state`가 HOME→SLEEP / SLEEP→HOME으로 바뀜 | 솔 0.1초 | 0.1초 |
| 경고음 | `warning` | 낮은 도 0.15초 + 쉼 0.1초, 3회 (마지막 쉼 없음) | 0.65초 |
| 도착음 | `arrival_event` | 미 0.2초 → 도 0.2초 | 0.4초 |
| 환영음 | `welcome_event` | 도 → 미 → 솔 → 높은 도, 각 0.15초 | 0.6초 |

- 재생 중 새 소리 조건이 오면 즉시 새 소리로 덮어쓴다.
- 같은 클럭에 여러 조건이 오면 **환영 > 도착 > 경고 > 확인** 순으로 하나만 재생. 승강기가 이미 우리 층에 있어 `confirm_event`와 `arrival_event`가 동시에 오면 도착음이 재생된다.
- `confirm_event`는 #과 0 수락 모두에서 오므로 귀가 수락에도 확인음이 난다.

## 6. parameter

모두 `home_top`의 parameter이며 같은 이름으로 하위 모듈에 전달된다. 사이클 수는 모듈 안에서 `CLK_FREQ`로 계산한다.

| parameter | 기본값 | 1 MHz 사이클 수 | 의미 |
| --- | --- | --- | --- |
| `CLK_FREQ` | `SA_CLK_FREQ` = 1000000 | | 클럭 주파수(Hz). 팀원 코어와 같은 이름 |
| `SERVO_FRAME_US` | 20000 | 20000 | 서보 PWM 주기 |
| `SERVO_CLOSE_US` | 700 | 700 | 0도(닫힘) 펄스 폭 |
| `SERVO_OPEN_US` | 1500 | 1500 | 90도(열림) 펄스 폭 |
| `STEP_NORMAL_SPS` | 200 | 5000 / step | 보통 속도 |
| `STEP_SLOW_SPS` | 50 | 20000 / step | 취침 저속 |
| `NOTE_C4_CHZ` | 26163 | 반전 1911 | 도 261.63 Hz (0.01 Hz 단위) |
| `NOTE_E4_CHZ` | 32963 | 반전 1517 | 미 329.63 Hz |
| `NOTE_G4_CHZ` | 39200 | 반전 1276 | 솔 392.00 Hz |
| `NOTE_C5_CHZ` | 52325 | 반전 956 | 높은 도 523.25 Hz |
| `BEEP_CONFIRM_MS` | 100 | 100000 | 확인음 길이 |
| `BEEP_WARN_MS` | 150 | 150000 | 경고음 한 번 길이 |
| `BEEP_WARN_GAP_MS` | 100 | 100000 | 경고음 사이 쉼 |
| `BEEP_ARRIVE_MS` | 200 | 200000 | 도착음 음 하나 길이 |
| `BEEP_WELCOME_MS` | 150 | 150000 | 환영음 음 하나 길이 |
| `LCD_POWER_US` | 40000 | 40000 | 전원 후 첫 명령까지 대기 |
| `LCD_CLEAR_US` | 2000 | 2000 | 0x01(클리어) 후 대기 |
| `LCD_CMD_US` | 50 | 50 | 그 외 명령·글자 후 대기 |
| `LCD_E_US` | 1 | 1 | E 펄스 폭 |
| `LCD_REFRESH_US` | 50000 | 50000 | 32글자 재전송 간격 |

계산식:

- 반전 간격 = `CLK_FREQ / (2 × 주파수)`, 반올림. 구현은 `(CLK_FREQ*100 + CHZ) / (2*CHZ)`.
- µs 값 → 사이클 = `CLK_FREQ/1000 × US / 1000`. LCD 값은 결과가 0이면 1로 보정.
- 32비트 parameter 연산 한계: 음 계산은 `CLK_FREQ ≤ 21 MHz`, LCD 50 ms 계산은 `CLK_FREQ ≤ 42 MHz`.

**바꾸는 방법** · `home_top` 인스턴스에서 override.

```verilog
home_top #(.SERVO_CLOSE_US(600), .SERVO_OPEN_US(1600)) u_home ( ... );
```

**서보 보정** · 보드에서 문이 0도/90도에 정확히 가지 않으면 `SERVO_CLOSE_US`와 `SERVO_OPEN_US`를 50 µs 단위로 조정한다. 일반적인 SG90 계열 범위는 500~2500 µs. 끝에서 서보가 떨거나 윙 소리가 나면 기계적 한계에 닿은 것이므로 값을 안쪽으로 줄인다. `home_standalone_top`에서 시험할 때는 그 안의 `home_top` 인스턴스에 override를 넣는다.

## 7. 모듈별 동작

**door_servo**

- 클럭 블록 하나. `cnt`가 0 ~ FRAME-1을 반복하고, `servo = (cnt < width)`를 레지스터로 출력한다.
- `width`는 프레임 마지막 사이클에 `door_open`을 보고 OPEN/CLOSE 중에서 다시 정한다. 프레임 중간에 `door_open`이 바뀌어도 깨진 펄스가 나가지 않는다.

**power_step**

- 조합 블록: 상태에서 `run`(회전 여부)과 `interval`(스텝 간격)을 결정한다.
- 클럭 블록: `run`일 때 `cnt`가 `interval`에 도달할 때마다 `phase`를 오른쪽으로 회전한다. `step`은 `run ? phase : 0000`을 레지스터로 출력한다. 리셋 중과 AWAY/RETURNING에서 `0000`.
- `>=` 비교라서 저속→보통 전환 시 카운터가 바로 넘어간다.

**room_light**

- 조합 블록 하나. 상태별 case, default는 소등.

**buzzer**

- 조합 블록 1 (시작 판단): 이벤트 펄스와 `sleep_toggle`(`prev_state`와 현재 상태 비교)로 `start`와 `start_id`를 정한다. 우선순위는 5절과 같다.
- 조합 블록 2 (순서표): `cur_id`, `idx`로 현재 칸의 `{반전 간격 t_half, 음 길이 t_on, 쉼 길이 t_off, 마지막 칸 t_last}`를 낸다. 소리당 최대 4칸.
- 클럭 블록:
  - `prev_state`를 저장한다.
  - `start`면 모든 카운터를 0으로 하고 새 소리를 시작한다.
  - 재생 중이면 음 구간에서 `tone_cnt`로 `piezo`를 반전하고, `dur_cnt`가 `t_on`에 도달하면 쉼 구간 또는 다음 칸으로 넘어간다. 마지막 칸이 끝나면 `playing = 0`.
  - 음이 끝날 때마다 `piezo`를 0으로 내린다.

**lcd_text**

- 조합 블록 1: `line1`, `line2` 128비트 문자열을 만든다. 첫 글자가 최상위 바이트.
- 조합 블록 2: 전송 순번 `idx`(0~37)의 `{rs, byte}`를 낸다.

  | `idx` | 내용 |
  | --- | --- |
  | 0~3 | 0x38, 0x0C, 0x06, 0x01 |
  | 4 | 0x80 |
  | 5~20 | 1행 글자 |
  | 21 | 0xC0 |
  | 22~37 | 2행 글자 |

- 클럭 블록 (시퀀서):

  | 단계 | 동작 |
  | --- | --- |
  | `S_POWER` | 40 ms 대기 |
  | `S_SETUP` | RS·DATA 출력, E = 0 |
  | `S_EHIGH` | E = 1을 `E_CYC` 동안 유지 |
  | `S_WAIT` | E = 0 상태로 50 µs (클리어 후 2 ms) 대기 |
  | `S_IDLE` | 50 ms 대기 후 `idx = 4`부터 다시 전송 |

- DATA는 E 상승 1사이클 전에 세팅되고 다음 SETUP까지 유지된다.

**home_standalone_top**

- 키 5개와 DIP 8개에 팀원의 `sync_debounce`(10 ms)를 쓰고, 키에는 `trigger`를 붙여 1클럭 펄스로 만든다.
- 내부 POR 카운터와 DIP 8로 `rst`를 만든다.
- KEY5는 `door_open`을 토글한다.

## 8. Vivado 시뮬레이션

1. **Design Sources**에 추가:
   - `rtl/home_top.v`, `rtl/door_servo.v`, `rtl/power_step.v`, `rtl/room_light.v`, `rtl/buzzer.v`, `rtl/lcd_text.v`
   - 헤더 `rtl/common/sa_params.vh`, `rtl/common/sa_defs.vh`
2. **Simulation Sources**에 `tb/tb_home.v`와 `tb/common/tb_util.vh`를 추가하고, `tb_home`을 우클릭 → **Set as Top**.
3. include 파일을 못 찾는다는 오류가 나면 **Settings → General → Verilog options → Include Directories**에 `rtl/common`, `tb/common`을 추가.
4. **Run Behavioral Simulation**. 기본 실행 시간이 1000 ns이므로 Tcl Console에서 `run all`을 입력한다. Testbench가 끝나면 `$finish`로 멈춘다. 약 0.8초 분량의 시뮬레이션 시간을 돈다.
5. Tcl Console에서 `[PASS]`/`[FAIL]` 줄과 마지막 `TEST PASSED (n checks)` 또는 `TEST FAILED`를 확인한다. 실패한 검사는 `CHECK FAILED: ... (actual=.. expected=..)`로 출력된다.

Testbench는 `CLK_FREQ = 10000`인 `dut`(100배 빠름)와 기본값 1 MHz인 `dut1` 두 개를 사용한다. `dut` 기준 기대값은 서보 7/15/200 사이클, 스텝 50/200, 반전 간격 도 19·미 15·솔 13·높은 도 10.

| 시나리오 | 입력 | 기대 결과 |
| --- | --- | --- |
| 0 리셋 + LCD 초기화 (요구 6) | 리셋 후 해제 | 리셋 중 step·piezo·servo·E = 0. LCD 바이트 `38 0C 06 01 80 "SMART HOME  F:7 " C0 "WELCOME HOME    "` 순서, 이후 주기 갱신 |
| 0 HOME 출력 | | 서보 7/200, LED 흰색, 스텝 50 간격·순서 1000→0100→0010→0001 |
| 1 외출 | PREP + `confirm_event` → `door_open=1` + `arrival_event` → AWAY + `door_open=0` | 확인음(솔), LCD `READY TO GO` → 도착음(미, 도), 서보 15 → 서보 7, LED 소등, 스텝 정지, LCD `AWAY MODE` |
| 2 귀가 | RETURNING + `confirm_event` → HOME + `door_open=1` + `welcome_event` → `door_open=0` | 확인음, 소등·정지, LCD `COMING HOME` → 환영음(도 미 솔 높은 도), 서보 15, 흰색, 스텝 50 → 서보 7, LCD `WELCOME HOME` |
| 3 취침 | HOME → SLEEP → HOME | 전이마다 확인음, SLEEP 동안 LED `0001/0001/0000`, 스텝 200 간격, LCD `SLEEP MODE`, 추가 소리 없음 |
| 4 경고음 | `warning` | 도-쉼-도-쉼-도, 총 6500 사이클 |
| 5 동시·덮어쓰기 | `confirm_event`+`arrival_event` 같은 클럭 / 환영음 재생 중 `confirm_event` | 도착음만 재생 / 환영음 도가 끊기고 솔 0.1초 후 종료 |
| 7 1 MHz 기본값 | `dut1` | 서보 700/20000, 1500/20000. 환영음 반전 간격 1911, 1517, 1276, 956. LCD 첫 E까지 ≥ 40000, 명령 간격 ≥ 50, 클리어 후 ≥ 2000 |

문 열린 동안 취침 금지, AWAY에서 # 무시 같은 상태 판단은 팀원의 [tb_house_ctrl.v](tb/tb_house_ctrl.v)와 [tb_core_interface.v](tb/tb_core_interface.v)가 검증한다.

**파형에서 볼 신호** · `hs`, `door`, `conf`, `warn`, `arr`, `wel`, `servo`, `step`, `led_r/g/b`, `piezo`, `lcd_e`, `lcd_rs`, `lcd_data`, `dut.u_buzz.cur_id`, `dut.u_buzz.idx`, `dut.u_buzz.playing`, `dut.u_lcd.phase`, `dut.u_lcd.idx`.

GitHub의 CI(`scripts/ci_test.sh`)도 `tb/tb_*.v`를 전부 Icarus Verilog로 돌리므로 `main` 대상 PR과 `main` 병합 때 자동으로 검증된다.

## 9. 보드 단독 테스트

`home_standalone_top`을 Top으로, `constraints/home_standalone.xdc`만 활성화해 비트스트림을 만든다. `smart_apartment.xdc`는 **Disable File** 처리한다. Design Sources에는 8절 1단계 파일에 `rtl/home_standalone_top.v`, `rtl/common/sync_debounce.v`, `rtl/common/trigger.v`를 더한다.

**입력 배정**

| 보드 | 신호 | 비고 |
| --- | --- | --- |
| DIP 1~4 | `home_floor` | DIP 1 = MSB (팀원 규칙과 동일). 예: `0111` = 7층 |
| DIP 5~7 | `house_state` | DIP 5 = MSB. `000` HOME, `001` PREP, `010` AWAY, `011` RETURNING, `100` SLEEP |
| DIP 8 | `rst` | ON = 리셋 |
| KEY01 (키 1) | `confirm_event` | |
| KEY02 (키 2) | `warning` | |
| KEY03 (키 3) | `arrival_event` | |
| KEY04 (키 4) | `welcome_event` | |
| KEY05 (키 5) | `door_open` 토글 | |

DIP 5만 올리면 `000 → 100`이라 실제 시스템처럼 HOME ↔ SLEEP 전환과 확인음을 시험할 수 있다.

**체크리스트**

- [ ] CLOCK SELECT 1 MHz
- [ ] PIEZO ENABLE ON
- [ ] 키패드 모드 PUSH SWITCH
- [ ] 서보·스텝모터 커넥터 연결, 모터 전원 확인
- [ ] LCD 글자가 안 보이면 명암(가변저항) 조정
- [ ] 시작 시 DIP 8을 ON → OFF 해서 리셋

**확인 순서**

1. DIP 1~4 = `0111`, DIP 5~7 = `000` → LCD `SMART HOME  F:7` / `WELCOME HOME`, LED 흰색, 스텝모터 회전.
2. KEY01 → 솔 짧게. KEY02 → 낮은 도 3번. KEY03 → 미 도. KEY04 → 도 미 솔 높은 도.
3. KEY05 → 서보 90도, 다시 KEY05 → 0도. 각도가 다르면 6절 서보 보정.
4. DIP 5 ON → 확인음, LED 1번만 어두운 주황, 스텝 느려짐, LCD `SLEEP MODE`. OFF → 확인음, 원래대로.
5. DIP 5~7 = `010` → 소등, 스텝 정지, LCD `AWAY MODE`. `011` → `COMING HOME`. `001` → 흰색·회전, `READY TO GO`.
6. 키를 누르고 있어도 소리는 한 번만 시작되는지 확인.

## 10. 알려진 한계와 TODO

- LCD 타이밍(40 ms, 50 µs, 2 ms, E 1 µs)은 데이터시트 기준이고 보드에서 검증하지 않았다. 글자가 깨지면 `LCD_CMD_US`, `LCD_E_US`를 늘리고, 그래도 안 되면 초기화 0x38을 3회 반복하는 방식으로 바꿔야 한다.
- 서보 펄스 폭은 보드별 보정 필요 (6절).
- DIP(ON = 1)와 스텝모터(1 = 코일 통전)는 보드에서 active-high로 확인했다. Full Color LED는 실습 코드 기준 active-high.
- 피에조는 수동(passive) 부저로 가정하고 사각파를 출력한다.
- 귀가 후 문 열림 시간은 핵심 제어부의 `RETURN_STOP_TIME`(기본 2초)을 따른다. 처음 계획한 3초로 하려면 코어 parameter를 3으로 바꾼다.
- 리셋 중 LED는 `house_state = HOME`이므로 흰색으로 켜진다.
- 단독 테스트에서는 `home_floor`를 보정하지 않으므로 DIP 1~4가 10 이상이면 LCD에 숫자 대신 `:` 등이 표시된다.
- FND 자리 선택은 수업 자료 기준 active-low(기본값 `FND_SEL_ACTIVE_LOW = 1`)로 두었다. 세그먼트 극성과 S0 위치는 보드에서 확인하지 않았다 (11절 보드 확인).

## 11. 통합 Top과 FND

**연결 구조**

```
keypad[11:0], dip[7:0] ─▶ smart_apartment_core ─┬─ house_state, door_open, home_floor, rst, 이벤트 ─▶ home_top ─▶ servo, step, led, piezo, lcd
                                                 └─ car_floor[7:0], home_floor[3:0] ────────────────▶ fnd_display ─▶ ar_seg, ar_sel, seg
```

- `smart_apartment_core`의 `car_state`, `car_dir`는 사용하지 않는다.
- `home_top`은 코어의 `rst`를 비동기 Reset으로 받는다. `fnd_display`는 Reset 입력이 없고 선언 초기값으로 시작해 리셋 중에도 계속 표시한다 (팀원 `input_ctrl`, `sync_debounce`와 같은 예외).

**Top 포트 (XDC 작성용)**

| 포트 | 방향 | 비트 순서 | 핀맵 이름 → 핀 |
| --- | --- | --- | --- |
| `clk`, `dip[7:0]`, `servo`, `step[3:0]`, `led_r/g/b[3:0]`, `piezo`, `lcd_*` | | 현재 `smart_apartment.xdc`와 같음 | 기존 할당 그대로 |
| `keypad[11:0]` | 입력 | `[0]`~`[8]` = 키 1~9, `[9]` = `*`, `[10]` = `0`, `[11]` = `#` | KEY01~KEY12 → K4 N8 N4 N1 P6 N6 L5 J2 K2 L7 L1 K6 (`keypad[i]` = KEY(i+1)) |
| `ar_seg[7:0]` | 출력 | `[0]`~`[6]` = a~g, `[7]` = dp | AR_SEG_A~G, DP → F1 F5 E2 E4 J1 J3 J7 H2 |
| `ar_sel[7:0]` | 출력 | `[i]` = S*i* | AR_SEG_S0~S7 → H4 H6 G1 G3 L6 K1 K3 K5 |
| `seg[7:0]` | 출력 | `[0]`~`[6]` = a~g, `[7]` = dp | SEG_A~G, DP → P1 P3 P7 N3 T5 R2 R4 R6 |

키패드 맨 아랫줄이 `* 0 #` 순서인 것은 보드에서 확인했다. 위 핀 중 다른 장치와 겹치는 핀은 없다.

**표시**

| FND | 내용 |
| --- | --- |
| 8자리 (왼쪽부터) | `A` · 공백 · 공백 · A 층 · `b` · 공백 · 공백 · B 층. 예: `A  3b  7` |
| 1자리 | 우리 집 층 (`home_floor`) |

- 숫자는 0~9만 표시하고 그 밖의 값은 공백. dp는 항상 꺼짐.
- 리셋 중(DIP 8 ON)에도 코어가 유지하는 층 값을 계속 표시한다. 전원 투입 직후 1자리 FND는 `2`.
- 자리 하나를 `FND_DIGIT_US` 동안 켜고 다음 자리로 넘어간다. 기본 1 ms, 8자리 한 바퀴 8 ms (125 Hz).

**parameter** (`smart_apartment_top`에서 지정)

| parameter | 기본값 | 의미 |
| --- | --- | --- |
| `CLK_FREQ` | `SA_CLK_FREQ` | 코어, home_top, fnd_display에 같은 값 전달 |
| `KEY_ACTIVE_LOW` | 0 | 1이면 키 눌림 = 0 (코어로 전달) |
| `FND_DIGIT_US` | 1000 | 8자리 FND 자리당 점등 시간 |
| `FND_SEG_ACTIVE_LOW` | 0 | 1이면 8자리 세그먼트 0 = 켜짐 |
| `FND_SEL_ACTIVE_LOW` | 1 | 1이면 자리 선택 0 = 선택. 4주차 수업 자료("표시할 7-Segment의 common 단자를 0으로 입력") 기준 |
| `FND_S0_LEFT` | 1 | 1이면 S0이 맨 왼쪽 자리, 0이면 S0이 맨 오른쪽 |
| `FND1_SEG_ACTIVE_LOW` | 0 | 1이면 1자리 세그먼트 0 = 켜짐 |

home_top의 서보·소리·LCD parameter는 Top에서 넘기지 않으므로 home_top 기본값을 쓴다. 보정이 필요하면 Top의 `u_home` 인스턴스에 override를 추가한다.

**Testbench** · [tb_smart_apartment_top.v](tb/tb_smart_apartment_top.v)는 `CLK_FREQ = 10000`인 Top 두 개를 돌린다. `dut0`은 모든 극성 기본값(자리 선택만 active-low), `dut1`은 키·세그먼트가 active-low, 자리 선택이 active-high이고 S0이 오른쪽이다. 두 극성을 모두 검사한다.

| 단계 | 입력 | 기대 결과 |
| --- | --- | --- |
| 전원 투입 | DIP 8 ON | `rst` = 1, 1자리 `2`, 8자리가 `A`/`b`와 코어의 `car_floor`를 10 사이클 간격으로 스캔 |
| 리셋 해제 | DIP 1~4 = `0111`, DIP 8 OFF | 우리 집 층 7, A·B 층 1~9, FND 표시가 코어 값과 일치 |
| 외출 | `#` | 두 Top 모두 PREP_OUT, 확인음이 `piezo`까지 전달, LED 흰색 |
| 운행 중 리셋 | DIP 1~4 = `1000`, DIP 8 ON | 1자리는 7 유지, 8자리 스캔 계속, 스텝·피에조 정지 |
| 재해제 | DIP 8 OFF | 우리 집 층 8, FND가 새 시작 층과 일치 |

**보드 확인** · Top을 `smart_apartment_top`으로, `smart_apartment.xdc`만 활성화한다 (`scripts/create_project.tcl`의 `top=smart_apartment_top`).

1. 8자리에서 `A`가 맨 오른쪽에 나오면 `FND_S0_LEFT = 0`.
2. 꺼져야 할 자리가 켜지고 켜져야 할 자리가 꺼지면 `FND_SEL_ACTIVE_LOW`를 반대로.
3. 숫자 모양이 반전(꺼질 획이 켜짐)되면 `FND_SEG_ACTIVE_LOW`, 1자리는 `FND1_SEG_ACTIVE_LOW`를 반대로.
4. 키 1~9, `*`, `0`, `#`이 뗄 때 동작하면 `KEY_ACTIVE_LOW = 1`.
