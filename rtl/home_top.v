`timescale 1ns / 1ps
`include "sa_params.vh"
module home_top #(
    parameter CLK_FREQ         = `SA_CLK_FREQ,
    parameter SERVO_FRAME_US   = 20000,
    parameter SERVO_CLOSE_US   = 700,
    parameter SERVO_OPEN_US    = 1500,
    parameter STEP_NORMAL_SPS  = 200,
    parameter STEP_SLOW_SPS    = 50,
    parameter NOTE_C4_CHZ      = 26163,
    parameter NOTE_E4_CHZ      = 32963,
    parameter NOTE_G4_CHZ      = 39200,
    parameter NOTE_C5_CHZ      = 52325,
    parameter BEEP_CONFIRM_MS  = 100,
    parameter BEEP_WARN_MS     = 150,
    parameter BEEP_WARN_GAP_MS = 100,
    parameter BEEP_ARRIVE_MS   = 200,
    parameter BEEP_WELCOME_MS  = 150,
    parameter LCD_POWER_US     = 40000,
    parameter LCD_CLEAR_US     = 2000,
    parameter LCD_CMD_US       = 50,
    parameter LCD_E_US         = 1,
    parameter LCD_REFRESH_US   = 50000
)(
    input  wire       clk,
    input  wire       rst,
    input  wire [2:0] house_state,
    input  wire       door_open,
    input  wire [3:0] home_floor,
    input  wire       warning,
    input  wire       confirm_event,
    input  wire       arrival_event,
    input  wire       welcome_event,
    output wire       servo,
    output wire [3:0] step,
    output wire [3:0] led_r,
    output wire [3:0] led_g,
    output wire [3:0] led_b,
    output wire       piezo,
    output wire       lcd_rs,
    output wire       lcd_rw,
    output wire       lcd_e,
    output wire [7:0] lcd_data
);
    door_servo #(
        .CLK_FREQ(CLK_FREQ), .SERVO_FRAME_US(SERVO_FRAME_US),
        .SERVO_CLOSE_US(SERVO_CLOSE_US), .SERVO_OPEN_US(SERVO_OPEN_US)
    ) u_servo (
        .clk(clk), .rst(rst), .door_open(door_open), .servo(servo)
    );

    power_step #(
        .CLK_FREQ(CLK_FREQ), .STEP_NORMAL_SPS(STEP_NORMAL_SPS), .STEP_SLOW_SPS(STEP_SLOW_SPS)
    ) u_step (
        .clk(clk), .rst(rst), .house_state(house_state), .step(step)
    );

    room_light u_light (
        .house_state(house_state), .led_r(led_r), .led_g(led_g), .led_b(led_b)
    );

    buzzer #(
        .CLK_FREQ(CLK_FREQ),
        .NOTE_C4_CHZ(NOTE_C4_CHZ), .NOTE_E4_CHZ(NOTE_E4_CHZ),
        .NOTE_G4_CHZ(NOTE_G4_CHZ), .NOTE_C5_CHZ(NOTE_C5_CHZ),
        .BEEP_CONFIRM_MS(BEEP_CONFIRM_MS), .BEEP_WARN_MS(BEEP_WARN_MS),
        .BEEP_WARN_GAP_MS(BEEP_WARN_GAP_MS), .BEEP_ARRIVE_MS(BEEP_ARRIVE_MS),
        .BEEP_WELCOME_MS(BEEP_WELCOME_MS)
    ) u_buzz (
        .clk(clk), .rst(rst), .house_state(house_state),
        .warning(warning), .confirm_event(confirm_event),
        .arrival_event(arrival_event), .welcome_event(welcome_event),
        .piezo(piezo)
    );

    lcd_text #(
        .CLK_FREQ(CLK_FREQ), .LCD_POWER_US(LCD_POWER_US), .LCD_CLEAR_US(LCD_CLEAR_US),
        .LCD_CMD_US(LCD_CMD_US), .LCD_E_US(LCD_E_US), .LCD_REFRESH_US(LCD_REFRESH_US)
    ) u_lcd (
        .clk(clk), .rst(rst), .house_state(house_state), .home_floor(home_floor),
        .lcd_rs(lcd_rs), .lcd_rw(lcd_rw), .lcd_e(lcd_e), .lcd_data(lcd_data)
    );
endmodule
