# 개발 규칙

스마트 아파트 컨트롤러(Combo II-DLD, Spartan-7, Vivado 2020.1, Verilog-2001) 팀 개발의 공통 기준을 정의한다.

## 1. 브랜치와 협업

### 1.1 브랜치 전략

| 브랜치 | 용도 |
|---|---|
| `main` | 유일한 기준 브랜치. 모든 변경은 PR로만 병합 |
| 그 밖의 기존 브랜치 (`develop` 등) | 삭제하지 않고 유지하되 사용하지 않음 |

- 모든 변경은 반드시 `main` 대상 PR로 올린다. `main`에 직접 Push하지 않는다.
- PR 병합은 매주 월요일에 한다.
- PR을 올리기 위한 작업 브랜치는 최신 `main`에서 만들고, 병합 후 삭제한다.
- 저장소 플랜(무료, 비공개)에서는 브랜치 보호를 쓸 수 없으므로 위 규칙은 팀 약속으로 지킨다.
- 다른 팀원이 담당한 모듈을 변경할 때는 사전에 협의한다.

### 1.2 Commit 규칙

Commit 메시지는 `type(scope): 설명` 형식을 사용하며 `scope`는 선택 사항이다.

| Type | 용도 |
|---|---|
| `feat` | 기능 추가 |
| `fix` | 오류 수정 |
| `refactor` | 동작 변화 없는 구조 개선 |
| `test` | Testbench 추가·수정 |
| `docs` | 문서 수정 |
| `ci` | CI 설정 변경 |
| `chore` | XDC, 스크립트, 설정 등 기타 |

- 본문은 변경 이유를 짧은 개조식으로 적는다.
- 하나의 Commit에는 하나의 목적만 담는다.

### 1.3 Pull Request 규칙

| 항목 | 규칙 |
|---|---|
| 대상 | `main` |
| 병합 시점 | 매주 월요일 |
| 병합 조건 | 기본 CI 통과. CI 실패 PR은 병합하지 않음. `INTERFACE.md` 변경은 팀원 전원 확인 |
| 병합 방식 | merge commit |

PR 본문은 다음 양식으로 작성한다.

```markdown
## 변경 사항
- 

## 검증
- 기본 CI: 통과 / 실패
- 보드: 확인 / 미확인

## 미해결 사항
- 없음
```

## 2. CI

| CI | 실행 시점 | 내용 |
|---|---|---|
| 기본 (`test`) | `main` 대상 PR, `main` Push(병합 포함) | 개별 Testbench 전체 실행 |
| 강화 (`final-validation`) | `main` Push(병합 포함)만 | 필수 항목, Lint, Top 컴파일, XDC 대조, 시스템 통합 Testbench |

- 저장소 플랜에서 Branch Protection을 쓸 수 없어 CI 실패 PR의 병합은 자동으로 막히지 않는다. CI가 실패한 PR은 병합하지 않는 것을 팀 규칙으로 지킨다.
- 기본 CI에서 미구현 필수 항목은 `NOT IMPLEMENTED`로 표시되며 실패로 처리되지 않는다. 강화 CI에서는 실패로 처리된다.
- 실패 항목은 실행 로그 끝의 `CI SUMMARY` 표에서 확인한다.
- 월요일에는 기능별 PR을 순차 병합하고, 마지막 병합 커밋의 강화 CI 통과 여부를 확인한다. 실패하면 즉시 수정 PR을 올린다.
- PR 전에 로컬에서 `bash scripts/ci_test.sh`를 실행해 마지막 줄 `ALL TESTS PASSED`를 확인한다.
- Vivado 합성, 구현, 타이밍, Bitstream은 CI에서 실행하지 않는다. 최종 통합 PR 병합 전에 로컬에서 확인하고 PR 본문에 결과를 적는다.

## 3. 디렉터리

```text
rtl/            제품 RTL (파일 1개 = 모듈 1개, 파일 이름 = 모듈 이름)
rtl/common/     공통 include(sa_params.vh, sa_defs.vh, sa_func.vh)와 공통 모듈
tb/             Testbench (tb_<모듈>.v), tb/system/ 시스템 통합 Testbench
constraints/    XDC (Top 모듈마다 1개)
scripts/        ci_test.sh, ci_strict.sh, create_project.tcl
team-docs/      팀 문서 (개발 규칙, 작업 일지)
```

- Vivado 프로젝트 폴더와 합성·구현 결과물은 Git에 올리지 않는다(`.gitignore`).

## 4. 인터페이스 기준 문서

- `smart_apartment_core`의 포트, 인코딩, 타이밍은 [INTERFACE.md](../INTERFACE.md)가 기준이다.
- 출력부(`home_top`)의 입출력은 [HOME.md](../HOME.md)가 기준이다.
- 인터페이스 변경은 1.3절에 따라 팀원 확인 후 반영한다.

## 5. 보드 작업

### 5.1 보드 핀 배정

- 핀 번호는 `Xilinx S7 Pin Map.xlsx`의 "DLD-Spartan7-Peripheral" 시트가 기준이다. 이 파일은 저장소에 없으므로 팀 공유 위치에서 받는다(공유 위치 미정).
- XDC는 Top 모듈마다 1개를 두고, 사용하지 않는 XDC는 Vivado에서 Disable 처리한다.
- 핀맵에 없는 정보(키 라벨과 비트 대응, 신호 극성, FND 자리 위치)는 보드에서 확인한 뒤 XDC 주석과 작업 일지에 기록한다.

### 5.2 보드 테스트 전 확인

- [ ] CLOCK SELECT 1 MHz
- [ ] PIEZO ENABLE ON
- [ ] 키패드 모드 PUSH SWITCH (KEYPAD 모드에서는 KEY06~KEY12가 행·열 매트릭스로 동작)
- [ ] 서보·스텝모터 커넥터와 전원
- [ ] 시작 시 DIP 8을 ON에서 OFF로 바꿔 리셋
