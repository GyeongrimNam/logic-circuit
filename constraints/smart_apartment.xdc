## ============================================================
## 스마트 아파트 컨트롤러  /  Top: smart_apartment_top
## 보드: Combo II-DLD (Spartan-7)
## 핀 번호: Xilinx_S7_Pin_Map.xlsx(DLD-Spartan7-Peripheral 시트) 기준
## 핀 번호는 핀맵으로 확인됨. 키패드 라벨 대응과 FND·키 극성은 보드 동작 검증 전(해당 절 주석 참조)
## ============================================================

## ---- Clock : FPGA_CLK1 (B6), 보드 클럭 조절부 1MHz ----
set_property -dict { PACKAGE_PIN B6   IOSTANDARD LVCMOS33 } [get_ports clk]
create_clock -name sys_clk -period 1000.000 [get_ports clk]

## ---- DIP 1~8 : dip[0] = DIP 1 ... dip[7] = DIP 8 (DIP 1~4 우리 집 층, MSB = DIP 1) ----
set_property -dict { PACKAGE_PIN Y1   IOSTANDARD LVCMOS33 } [get_ports {dip[0]}]
set_property -dict { PACKAGE_PIN W3   IOSTANDARD LVCMOS33 } [get_ports {dip[1]}]
set_property -dict { PACKAGE_PIN U2   IOSTANDARD LVCMOS33 } [get_ports {dip[2]}]
set_property -dict { PACKAGE_PIN T1   IOSTANDARD LVCMOS33 } [get_ports {dip[3]}]
## DIP 5 (취침), DIP 6~7 (미사용), DIP 8 (초기화). 핵심 제어부의 dip[7:0] 포트 전체에 핀 할당
set_property -dict { PACKAGE_PIN W4   IOSTANDARD LVCMOS33 } [get_ports {dip[4]}]
set_property -dict { PACKAGE_PIN W1   IOSTANDARD LVCMOS33 } [get_ports {dip[5]}]
set_property -dict { PACKAGE_PIN V4   IOSTANDARD LVCMOS33 } [get_ports {dip[6]}]
set_property -dict { PACKAGE_PIN U4   IOSTANDARD LVCMOS33 } [get_ports {dip[7]}]

## ---- Keypad keypad[11:0] : PUSH SWITCH 모드 12키 (KEY01~KEY12) ----
## keypad[i] = KEY(i+1), 라벨 순서 1~9, *, 0, # (INTERFACE.md 키패드 비트 정의와 동일)
## KEY 번호와 핀의 대응은 핀맵으로 확인됨. KEY 번호와 보드 버튼 라벨의 순차 대응(위에서부터 1,2,3 / 4,5,6 / 7,8,9 / *,0,#)은
## 보드 동작 검증 전. 눌림 극성도 보드 검증 전이며 smart_apartment_top의 KEY_ACTIVE_LOW(기본 0)로 설정
set_property -dict { PACKAGE_PIN K4  IOSTANDARD LVCMOS33 } [get_ports {keypad[0]}]   ;## KEY01, 버튼 1
set_property -dict { PACKAGE_PIN N8  IOSTANDARD LVCMOS33 } [get_ports {keypad[1]}]   ;## KEY02, 버튼 2
set_property -dict { PACKAGE_PIN N4  IOSTANDARD LVCMOS33 } [get_ports {keypad[2]}]   ;## KEY03, 버튼 3
set_property -dict { PACKAGE_PIN N1  IOSTANDARD LVCMOS33 } [get_ports {keypad[3]}]   ;## KEY04, 버튼 4
set_property -dict { PACKAGE_PIN P6  IOSTANDARD LVCMOS33 } [get_ports {keypad[4]}]   ;## KEY05, 버튼 5
set_property -dict { PACKAGE_PIN N6  IOSTANDARD LVCMOS33 } [get_ports {keypad[5]}]   ;## KEY06, 버튼 6
set_property -dict { PACKAGE_PIN L5  IOSTANDARD LVCMOS33 } [get_ports {keypad[6]}]   ;## KEY07, 버튼 7
set_property -dict { PACKAGE_PIN J2  IOSTANDARD LVCMOS33 } [get_ports {keypad[7]}]   ;## KEY08, 버튼 8
set_property -dict { PACKAGE_PIN K2  IOSTANDARD LVCMOS33 } [get_ports {keypad[8]}]   ;## KEY09, 버튼 9
set_property -dict { PACKAGE_PIN L7  IOSTANDARD LVCMOS33 } [get_ports {keypad[9]}]   ;## KEY10, 버튼 *
set_property -dict { PACKAGE_PIN L1  IOSTANDARD LVCMOS33 } [get_ports {keypad[10]}]   ;## KEY11, 버튼 0
set_property -dict { PACKAGE_PIN K6  IOSTANDARD LVCMOS33 } [get_ports {keypad[11]}]   ;## KEY12, 버튼 #

## ---- Servo : SERVO_CTRL (AA22) ----
set_property -dict { PACKAGE_PIN AA22 IOSTANDARD LVCMOS33 } [get_ports servo]

## ---- Full Color LED ----
set_property -dict { PACKAGE_PIN T2   IOSTANDARD LVCMOS33 } [get_ports {led_r[0]}]
set_property -dict { PACKAGE_PIN U1   IOSTANDARD LVCMOS33 } [get_ports {led_r[1]}]
set_property -dict { PACKAGE_PIN P2   IOSTANDARD LVCMOS33 } [get_ports {led_r[2]}]
set_property -dict { PACKAGE_PIN R3   IOSTANDARD LVCMOS33 } [get_ports {led_r[3]}]
set_property -dict { PACKAGE_PIN U5   IOSTANDARD LVCMOS33 } [get_ports {led_g[0]}]
set_property -dict { PACKAGE_PIN V1   IOSTANDARD LVCMOS33 } [get_ports {led_g[1]}]
set_property -dict { PACKAGE_PIN R7   IOSTANDARD LVCMOS33 } [get_ports {led_g[2]}]
set_property -dict { PACKAGE_PIN T6   IOSTANDARD LVCMOS33 } [get_ports {led_g[3]}]
set_property -dict { PACKAGE_PIN U3   IOSTANDARD LVCMOS33 } [get_ports {led_b[0]}]
set_property -dict { PACKAGE_PIN W2   IOSTANDARD LVCMOS33 } [get_ports {led_b[1]}]
set_property -dict { PACKAGE_PIN R5   IOSTANDARD LVCMOS33 } [get_ports {led_b[2]}]
set_property -dict { PACKAGE_PIN T3   IOSTANDARD LVCMOS33 } [get_ports {led_b[3]}]

## ---- Step Motor : step[3:0] = {A, B, /A, /B} ----
set_property -dict { PACKAGE_PIN Y20  IOSTANDARD LVCMOS33 } [get_ports {step[3]}]
set_property -dict { PACKAGE_PIN Y22  IOSTANDARD LVCMOS33 } [get_ports {step[2]}]
set_property -dict { PACKAGE_PIN AA20 IOSTANDARD LVCMOS33 } [get_ports {step[1]}]
set_property -dict { PACKAGE_PIN AA21 IOSTANDARD LVCMOS33 } [get_ports {step[0]}]

## ---- Piezo : PIEZO (Y21) ----
set_property -dict { PACKAGE_PIN Y21  IOSTANDARD LVCMOS33 } [get_ports piezo]

## ---- Text LCD ----
set_property -dict { PACKAGE_PIN G6   IOSTANDARD LVCMOS33 } [get_ports lcd_rs]
set_property -dict { PACKAGE_PIN D6   IOSTANDARD LVCMOS33 } [get_ports lcd_rw]
set_property -dict { PACKAGE_PIN A6   IOSTANDARD LVCMOS33 } [get_ports lcd_e]
set_property -dict { PACKAGE_PIN A4   IOSTANDARD LVCMOS33 } [get_ports {lcd_data[0]}]
set_property -dict { PACKAGE_PIN B2   IOSTANDARD LVCMOS33 } [get_ports {lcd_data[1]}]
set_property -dict { PACKAGE_PIN C3   IOSTANDARD LVCMOS33 } [get_ports {lcd_data[2]}]
set_property -dict { PACKAGE_PIN D4   IOSTANDARD LVCMOS33 } [get_ports {lcd_data[3]}]
set_property -dict { PACKAGE_PIN A2   IOSTANDARD LVCMOS33 } [get_ports {lcd_data[4]}]
set_property -dict { PACKAGE_PIN C5   IOSTANDARD LVCMOS33 } [get_ports {lcd_data[5]}]
set_property -dict { PACKAGE_PIN C1   IOSTANDARD LVCMOS33 } [get_ports {lcd_data[6]}]
set_property -dict { PACKAGE_PIN D1   IOSTANDARD LVCMOS33 } [get_ports {lcd_data[7]}]

## ---- FND : 세그먼트 비트 순서 bit0 = a ... bit6 = g, bit7 = dp (seg7_decode, fnd_display 기준) ----
## 핀 번호는 핀맵으로 확인됨. 세그먼트·자리 선택 극성(FND_SEG_ACTIVE_LOW, FND_SEL_ACTIVE_LOW, FND1_SEG_ACTIVE_LOW)과
## 8자리 FND의 S0 위치(FND_S0_LEFT)는 보드 동작 검증 전. 현재 Top 파라미터 기본값을 유지

## 1자리 FND : seg[7:0] = SEG_A ~ SEG_G, SEG_DP
set_property -dict { PACKAGE_PIN P1  IOSTANDARD LVCMOS33 } [get_ports {seg[0]}]   ;## SEG_A
set_property -dict { PACKAGE_PIN P3  IOSTANDARD LVCMOS33 } [get_ports {seg[1]}]   ;## SEG_B
set_property -dict { PACKAGE_PIN P7  IOSTANDARD LVCMOS33 } [get_ports {seg[2]}]   ;## SEG_C
set_property -dict { PACKAGE_PIN N3  IOSTANDARD LVCMOS33 } [get_ports {seg[3]}]   ;## SEG_D
set_property -dict { PACKAGE_PIN T5  IOSTANDARD LVCMOS33 } [get_ports {seg[4]}]   ;## SEG_E
set_property -dict { PACKAGE_PIN R2  IOSTANDARD LVCMOS33 } [get_ports {seg[5]}]   ;## SEG_F
set_property -dict { PACKAGE_PIN R4  IOSTANDARD LVCMOS33 } [get_ports {seg[6]}]   ;## SEG_G
set_property -dict { PACKAGE_PIN R6  IOSTANDARD LVCMOS33 } [get_ports {seg[7]}]   ;## SEG_DP

## 8자리 FND 세그먼트 : ar_seg[7:0] = AR_SEG_A ~ AR_SEG_G, AR_SEG_DP
set_property -dict { PACKAGE_PIN F1  IOSTANDARD LVCMOS33 } [get_ports {ar_seg[0]}]   ;## AR_SEG_A
set_property -dict { PACKAGE_PIN F5  IOSTANDARD LVCMOS33 } [get_ports {ar_seg[1]}]   ;## AR_SEG_B
set_property -dict { PACKAGE_PIN E2  IOSTANDARD LVCMOS33 } [get_ports {ar_seg[2]}]   ;## AR_SEG_C
set_property -dict { PACKAGE_PIN E4  IOSTANDARD LVCMOS33 } [get_ports {ar_seg[3]}]   ;## AR_SEG_D
set_property -dict { PACKAGE_PIN J1  IOSTANDARD LVCMOS33 } [get_ports {ar_seg[4]}]   ;## AR_SEG_E
set_property -dict { PACKAGE_PIN J3  IOSTANDARD LVCMOS33 } [get_ports {ar_seg[5]}]   ;## AR_SEG_F
set_property -dict { PACKAGE_PIN J7  IOSTANDARD LVCMOS33 } [get_ports {ar_seg[6]}]   ;## AR_SEG_G
set_property -dict { PACKAGE_PIN H2  IOSTANDARD LVCMOS33 } [get_ports {ar_seg[7]}]   ;## AR_SEG_DP

## 8자리 FND 자리 선택 : ar_sel[i] = AR_SEG_Si
set_property -dict { PACKAGE_PIN H4  IOSTANDARD LVCMOS33 } [get_ports {ar_sel[0]}]   ;## AR_SEG_S0
set_property -dict { PACKAGE_PIN H6  IOSTANDARD LVCMOS33 } [get_ports {ar_sel[1]}]   ;## AR_SEG_S1
set_property -dict { PACKAGE_PIN G1  IOSTANDARD LVCMOS33 } [get_ports {ar_sel[2]}]   ;## AR_SEG_S2
set_property -dict { PACKAGE_PIN G3  IOSTANDARD LVCMOS33 } [get_ports {ar_sel[3]}]   ;## AR_SEG_S3
set_property -dict { PACKAGE_PIN L6  IOSTANDARD LVCMOS33 } [get_ports {ar_sel[4]}]   ;## AR_SEG_S4
set_property -dict { PACKAGE_PIN K1  IOSTANDARD LVCMOS33 } [get_ports {ar_sel[5]}]   ;## AR_SEG_S5
set_property -dict { PACKAGE_PIN K3  IOSTANDARD LVCMOS33 } [get_ports {ar_sel[6]}]   ;## AR_SEG_S6
set_property -dict { PACKAGE_PIN K5  IOSTANDARD LVCMOS33 } [get_ports {ar_sel[7]}]   ;## AR_SEG_S7

