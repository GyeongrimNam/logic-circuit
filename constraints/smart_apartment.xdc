## ============================================================
## 스마트 아파트 컨트롤러  /  Top: smart_apartment_top
## 보드: Combo II-DLD (Spartan-7) - Xilinx_S7_Pin_Map.xlsx 기준
## 실습 XDC(reference/)에서 확인된 핀만 기재. 나머지는 미확정(requirements.md O-10)
## ============================================================

## ---- Clock : FPGA_CLK1 (B6), 보드 클럭 조절부 1MHz ----
set_property -dict { PACKAGE_PIN B6   IOSTANDARD LVCMOS33 } [get_ports clk]
create_clock -name sys_clk -period 1000.000 [get_ports clk]

## ---- DIP 1~4 : 우리 집 층 (dip[0] = DIP 1 = MSB) ----
set_property -dict { PACKAGE_PIN Y1   IOSTANDARD LVCMOS33 } [get_ports {dip[0]}]
set_property -dict { PACKAGE_PIN W3   IOSTANDARD LVCMOS33 } [get_ports {dip[1]}]
set_property -dict { PACKAGE_PIN U2   IOSTANDARD LVCMOS33 } [get_ports {dip[2]}]
set_property -dict { PACKAGE_PIN T1   IOSTANDARD LVCMOS33 } [get_ports {dip[3]}]
## TBD: dip[4] (DIP 5 취침), dip[7] (DIP 8 초기화), dip[5:6] 미사용

## ---- Keypad keypad[11:0] : TBD (PUSH SWITCH 모드 12키 핀 확인 필요) ----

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

## ---- TBD: 8자리 FND, 1자리 FND (O-7, O-10) ----
