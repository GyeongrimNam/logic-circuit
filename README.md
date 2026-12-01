# 엘리베이터 연동 스마트 아파트 제어 시스템

## 1. 프로젝트 개요

9층 아파트의 엘리베이터 2대를 제어하고, 입주민의 외출·귀가·취침에 따라 집 상태와 출력 장치를 제어하는 FPGA 기반 스마트 아파트 시스템.

**출력 장치 제어부** · 스마트홈 출력부(서보, 스텝모터, Full Color LED, 피에조, LCD), FND, 통합 Top `smart_apartment_top` 구현. 통합 XDC는 74개 포트 비트 전체에 핀을 할당함. 키패드 라벨 대응과 키·FND 극성은 보드 동작 검증 전. [스마트홈 출력부 문서](HOME.md)

## 2. 시스템 구조 및 설계 기준

| 항목 | 설계 기준 |
| --- | --- |
| 제어 타이밍 | 단일 1 MHz 클럭. 이동·정차는 클럭 인에이블로 제어 |
| 공통 운행 시간 | 층간 이동 1초. 일반 탑승과 일반·외출 운행의 1층 하차 정차 각 2초 |

| 운행 | 키 | 탑승 층 | 목적지 |
| --- | --- | --- | --- |
| 일반 | `1`~`9` | 호출 층 | 1층 |
| 외출 | `#` | 우리 집 층 | 1층 |
| 귀가 | `0` | 1층 | 우리 집 층 |

```mermaid
flowchart LR
    A[키패드 입력] --> B[호출 등록]
    B --> C[호출 순서 결정]
    C --> D[엘리베이터 배정]
    D --> E[이동 및 정차]
    E --> F[운행 상태 전달]
```

### 스마트홈 State Machine

```mermaid
stateDiagram-v2
    direction LR
    state "재실(HOME)" as HOME
    state "외출 준비(PREP_OUT)" as PREP_OUT
    state "외출(AWAY)" as AWAY
    state "귀가 중(RETURNING)" as RETURNING
    state "취침(SLEEP)" as SLEEP
    [*] --> HOME
    HOME --> PREP_OUT : 외출 수락
    PREP_OUT --> AWAY : 우리 집 층에서 출발
    AWAY --> RETURNING : 귀가 수락
    RETURNING --> HOME : 우리 집 층 도착
    HOME --> SLEEP : 문 닫힘 · DIP 5 켜짐
    SLEEP --> HOME : DIP 5 꺼짐
```

## 3. 초기화 및 입력 처리

### 초기화와 LFSR

- DIP 8 · 시스템 초기화
- DIP 1~4 · 우리 집 층 설정(2~9층)
- 8비트 LFSR · 엘리베이터 A·B의 초기 층 생성
- 두 승강기의 초기 층이 같으면 B의 위치 조정

### 입력 동기화·Debounce·Trigger

| 단계 | 역할 |
| --- | --- |
| 동기화 | 외부 입력을 FPGA의 클럭에 맞춰 처리 |
| Debounce | 버튼 입력 시 발생하는 신호 떨림 제거(10 ms) |
| Trigger | 버튼을 길게 눌러도 한 번만 입력되도록 처리 |

## 4. 엘리베이터 제어 기능

### 4.1 호출 처리

- 키패드 1~9로 해당 층의 일반 호출 등록
- Bitmask를 사용하여 층별 호출 관리
- 대기 중이거나 이미 배정된 호출의 중복 등록 방지
- Priority Encoder를 사용하여 동시 입력 중 우선순위가 가장 높은 유효 입력 한 개 선택

**우선순위** · 귀가(0) → 외출(#) → 낮은 층의 일반 호출

이미 처리 중인 층의 중복 입력과 유효하지 않은 입력은 우선순위 비교에서 제외.

### 4.2 Strict Round Robin

**설계 목적**

특정 층의 호출이 반복적으로 우선 처리되는 문제를 방지하고, 각 층에 순환 방식으로 배정 기회 제공.

**동작 원리**

미배정 호출을 9비트 Bitmask로 관리. Pointer가 가리키는 층부터 순환 탐색해 처음 발견한 대기 호출을 선택하며, 9층 다음에는 1층부터 계속 탐색.

**예시** · 2층, 5층, 8층 호출이 대기 중인 경우

| 층 | 1F | 2F | 3F | 4F | 5F | 6F | 7F | 8F | 9F |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Bitmask | 0 | 1 | 0 | 0 | 1 | 0 | 0 | 1 | 0 |

- 탐색 시작 시 Pointer는 4층
- 배정 순서는 5층 → 8층 → 2층

새로운 호출이 없고 각 배정이 성공한다고 가정한 예시.

**설계 기준**

- 배정 성공 시 해당 호출을 대기 목록에서 제거하고 Pointer를 배정된 층의 다음 층으로 이동
- 배정 실패 시 호출과 Pointer 유지
- 선택된 호출이 배정될 때까지 후순위 일반 호출 대기

### 4.3 ETA 기반 승강기 배정

**설계 목적**

층간 거리, 현재 운행 상태, 중간 정차 시간을 고려해 호출 층에 가장 빨리 도착할 수 있는 승강기를 배정.

**ETA 계산 방식**

| 승강기 상태 | 예상 도착 시간 |
| --- | --- |
| 대기 중 | 층간 이동 시간 |
| 이동 중 | 현재 이동 잔여 시간 + 이후 이동 시간 + 중간 정차 시간 |
| 정차 중 | 현재 정차 잔여 시간 + 이동 시간 + 중간 정차 시간 |

**승강기 배정 예시** · 5층에서 일반 호출이 발생한 경우

| 구분 | 승강기 A | 승강기 B |
| --- | --- | --- |
| 현재 위치 | 3층에서 4층으로 이동 중 | 2층 |
| 운행 상태 | 상승 중 | 대기 중 |
| 중간 정차 | 4층 | 없음 |
| ETA 계산 | 1 + 2 + 1 | 3 × 1 |
| 예상 도착 시간 | 4초 | 3초 |
| 배정 결과 | 미선택 | 선택 |

층간 이동 1초, 일반 정차 2초, A의 현재 이동 잔여 시간 1초를 가정. A가 5층에 더 가깝지만 4층 정차가 예정되어 있으므로 ETA가 더 짧은 B를 배정.

**배정 기준**

- 일반 호출은 대기 중이거나 진행 방향의 호출을 수락할 수 있는 일반 운행 승강기에 배정
- 외출·귀가는 대기 중인 승강기에만 배정
- 수락 가능한 승강기 중 ETA가 가장 짧은 승강기 선택
- ETA가 동일하면 승강기 A 선택

### 4.4 Handshake

**설계 목적**

승강기를 선택한 시점과 실제 배정 요청을 수락하는 시점 사이에 승강기 상태가 변경되더라도 호출이 누락되지 않도록 설계.

**일반 호출의 Handshake**

```mermaid
%%{init: {"sequence": {"width": 120, "actorFontSize": 13, "noteFontSize": 12, "messageFontSize": 12}}}%%
sequenceDiagram
    participant D as 배정기 (Dispatcher)
    participant E as 엘리베이터

    D->>E: 배정 요청 (assign_valid)
    Note over E: 현재 상태에서 수락 가능 여부 확인

    alt 수락 가능
        E-->>D: 수락 (assign_accept = 1)
        Note over D: 배정 확정 및 대기 호출 제거
    else 수락 불가능
        E-->>D: 미수락 (assign_accept = 0)
        Note over D: 대기 호출 유지 및 재시도
    end
```

- **수락 가능** · 승강기가 대기 중이거나 일반 운행 중 호출 층이 진행 방향 앞에 있으면, 배정을 확정하고 대기 목록에서 호출 제거.
- **수락 불가능** · 예를 들어 하강 중인 승강기가 이미 호출 층을 지나쳤다면, 해당 호출을 대기 목록에 유지하고 다음 배정 기회에 재시도.

### 4.5 Collective Control

**설계 목적**

진행 방향에 있는 여러 일반 호출을 한 번의 운행으로 처리.

**추가 호출 수락 및 정차 기준**

| 이동 방향 | 추가로 수락할 수 있는 층 | 정차 순서 |
| --- | --- | --- |
| 상승 | 현재 층보다 높은 층 | 낮은 층부터 높은 층 순서 |
| 하강 | 현재 층보다 낮은 층 | 높은 층부터 낮은 층 순서 |

상승 경로에 남은 호출을 모두 처리한 뒤 하강으로 전환. 하강을 시작한 승강기는 위층 호출을 추가 수락하지 않으며, 아래층에 배정된 호출을 처리한 뒤 재상승 없이 1층에서 운행 종료.

**층별 이동 경로 예시**

2층에서 대기 중인 승강기가 6층 호출을 수락한 상황. 이후 해당 승강기에 다음 호출이 추가로 배정된 경우를 가정.

| 운행 구간 | 추가 호출 | 정차 순서 |
| --- | --- | --- |
| 상승 | 3층에서 상승 중 4층·8층 호출 수락 | 4층 → 6층 → 8층 |
| 하강 | 7층에서 하강 중 5층·3층 호출 수락. 9층 호출은 이 승강기가 수락하지 않음 | 5층 → 3층 → 1층 |

- 상승 경로: 2층 → 3층 → **4층** → 5층 → **6층** → 7층 → **8층**
- 하강 경로: 8층 → 7층 → 6층 → **5층** → 4층 → **3층** → 2층 → **1층**

굵게 표시한 층에서 정차.

### 4.6 엘리베이터 State Machine

이동 및 정차 시간은 2절의 공통 운행 시간과 5·6절의 외출·귀가 정차 시간을 적용.

```mermaid
stateDiagram-v2
    direction LR
    state "대기(IDLE)" as IDLE
    state "이동(MOVING)" as MOVING
    state "정차(STOPPED)" as STOPPED
    [*] --> IDLE
    IDLE --> MOVING : 다른 층 탑승 요청 수락
    IDLE --> STOPPED : 현재 층 탑승 요청 수락
    MOVING --> STOPPED : 탑승 층 또는 목적지 도착
    STOPPED --> MOVING : 정차 종료 · 운행 계속
    STOPPED --> IDLE : 최종 정차 종료
```

## 5. 외출 기능

**입력** · 키패드 `#`

**실행 조건**

- 재실 상태
- 현관문 닫힘
- 취침 요청 없음

**동작 순서**

1. 대기 중인 엘리베이터 배정 및 외출 준비 상태 전환
2. 우리 집 층으로 이동
3. 도착 시 현관문 열림(5초)
4. 1층으로 출발 시 현관문 닫힘 및 외출 모드 전환
5. 1층 정차 완료 후 귀가 요청 허용

배정 가능한 승강기가 없으면 경고 신호를 출력하며, 배정 수락 전에 취침 조건이 충족되면 외출 요청을 취소.

## 6. 귀가 기능

**입력** · 키패드 `0`

**실행 조건**

- 외출 상태
- 기존 외출 운행 완료

**동작 순서**

1. 대기 중인 엘리베이터 신규 배정 및 귀가 중 상태 전환
2. 1층으로 이동 및 탑승 정차(2초)
3. 우리 집 층으로 이동
4. 도착 시 현관문 열림 및 재실 모드 전환
5. 정차 종료 후 현관문 닫힘(도착 2초 후)

외출에 사용한 승강기는 귀가용으로 별도 예약하지 않음.

## 7. 취침 기능

**입력** · DIP 5

- 재실 상태에서 현관문이 닫혀 있으면 취침 모드 전환
- 취침 중 외출·귀가 요청 제한
- 취침 중에도 일반 엘리베이터 호출 처리
- DIP 5 해제 시 재실 모드 복귀
- 외출 배정 확정 전 취침 요청 우선 처리
- 귀가 중 취침 요청은 귀가 및 현관문 닫힘 완료 후 반영

## 8. 출력 장치 제어

스마트홈 출력부(서보, 스텝모터, Full Color LED, 피에조, LCD)는 [home_top.v](rtl/home_top.v)로 구현되었으며, 상태별 동작과 parameter는 [스마트홈 출력부 문서](HOME.md) 참조. FND 구동은 [fnd_display.v](rtl/fnd_display.v), 보드 통합은 [smart_apartment_top.v](rtl/smart_apartment_top.v) (HOME.md 11절).

코어 출력의 포트, 타이밍 및 장치별 연결 기준은 [코어–출력부 인터페이스 명세](INTERFACE.md) 참조.

| 출력 장치 | 구현된 제어 신호 | 구동부 역할 | 구동부 상태 |
| --- | --- | --- | --- |
| 서보 | 문 상태 | 문 상태 신호를 열림·닫힘 위치에 해당하는 제어 펄스로 변환 | 구현 |
| FND | 승강기 층, 우리 집 층 | 승강기 층과 우리 집 층 표시 | 구현 |
| LED·스텝모터·LCD | 집 상태 | 집 상태에 따라 장치 구동 또는 표시 | 구현 |
| 피에조 | 경고, 확인·도착·환영 이벤트 | 이벤트별 알림음 출력 | 구현 |

## 9. 모듈 및 파일 구성

| 경로 | 역할 |
| --- | --- |
| [smart_apartment_core.v](rtl/smart_apartment_core.v) | 입력 처리, 배정기, 승강기 A·B, 집 상태 제어부를 연결 |
| [input_ctrl.v](rtl/input_ctrl.v) | 키·DIP 입력을 처리하고 리셋과 초기 층을 생성 |
| [dispatcher.v](rtl/dispatcher.v) | 호출을 등록하고 승강기에 배정 |
| [elevator_car.v](rtl/elevator_car.v) | 개별 승강기의 이동·정차를 제어하고 운행 이벤트를 생성 |
| [house_ctrl.v](rtl/house_ctrl.v) | 집 상태와 현관문 신호를 갱신 |
| [home_top.v](rtl/home_top.v) | 스마트홈 출력부 최상위. 서보·스텝모터·LED·피에조·LCD 구동부 연결 ([HOME.md](HOME.md)) |
| [home_standalone_top.v](rtl/home_standalone_top.v) | 스마트홈 출력부 보드 단독 테스트용 래퍼 |
| [smart_apartment_top.v](rtl/smart_apartment_top.v) | 보드 통합 Top. 코어, 출력부, FND 연결 |
| [fnd_display.v](rtl/fnd_display.v), [seg7_decode.v](rtl/seg7_decode.v) | 8자리 FND 스캔(승강기 A·B 층), 1자리 FND(우리 집 층) |
| [rtl/common/](rtl/common/) | 입력·타이밍 회로와 [기본 파라미터](rtl/common/sa_params.vh), [상태 인코딩](rtl/common/sa_defs.vh), [공통 판정 함수](rtl/common/sa_func.vh)를 제공 |
| [tb/](tb/) | 단위·통합 Testbench를 제공. [tb/system/](tb/system/)은 코어와 출력부를 연결한 시스템 통합 Testbench |
| [constraints/](constraints/) | 보드 핀과 클럭 제약을 정의 |
| [scripts/ci_test.sh](scripts/ci_test.sh) | 기본 CI. Icarus Verilog로 `tb/tb_*.v` 전체를 실행 |
| [scripts/ci_strict.sh](scripts/ci_strict.sh) | 강화 CI. 필수 항목, Lint, Top 컴파일, XDC 대조, 시스템 통합 Testbench |
| [scripts/ci_required.list](scripts/ci_required.list) | 최종 검증 필수 항목 목록 |
| [.github/workflows/ci.yml](.github/workflows/ci.yml) | GitHub Actions에서 기본·강화 CI를 실행 |

## 10. CI

| CI | 실행 조건 | 검증 항목 | 실패 기준 |
| --- | --- | --- | --- |
| 기본 (`test`) | `main` 대상 PR, `main` Push(병합 포함) | 개별 Testbench 전체 컴파일·실행 | 컴파일 오류, `CHECK FAILED`, `TEST PASSED` 없음, Timeout(120초) |
| 강화 (`final-validation`) | `main` Push(병합 포함)만 | 필수 항목, Verilator Lint, Top 컴파일, Top 포트–XDC 대조, 시스템 통합 Testbench | 필수 항목 누락, 주요 Lint 위반, 컴파일 오류, 핀 미할당·중복, 통합 Testbench 실패 |

- 강화 CI는 기본 CI의 개별 Testbench를 다시 실행하지 않는다. 연속 병합 시 진행 중인 이전 실행은 취소되고 마지막 커밋만 검증한다.
- 월요일 순차 병합 후 마지막 병합 커밋의 강화 CI 결과로 전체 시스템 상태를 확인한다.
- 기본 CI에서 미구현 필수 항목은 `NOT IMPLEMENTED`로 표시만 하고 실패로 처리하지 않는다. 강화 CI에서는 실패로 처리한다.
- Lint는 Latch, 다중 구동, 조합 루프, 포트 누락, 폭 잘림 등 주요 위반만 실패로 처리하고, 미사용 신호 같은 스타일 경고는 보고만 한다.
- 실패 항목은 실행 로그 끝의 `CI SUMMARY` 표에서 확인한다.
- Vivado 합성, 구현, 타이밍, Bitstream은 GitHub 호스팅 Runner에서 실행할 수 없어(설치 용량, 라이선스 로그인) 로컬 최종 검증으로 수행한다. 합성·구현 경고 확인, 타이밍 위반(WNS < 0) 없음, Bitstream 생성, 보드 동작 확인 순서로 진행한다.

로컬에서는 저장소 루트에서 `bash scripts/ci_test.sh`(Icarus Verilog 필요), `bash scripts/ci_strict.sh`(Icarus Verilog, Verilator 필요)로 같은 검증을 실행한다.
