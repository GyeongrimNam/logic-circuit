`timescale 1ns / 1ps
`include "sa_params.vh"
module smart_apartment_top #(
    parameter CLK_FREQ            = `SA_CLK_FREQ,
    parameter KEY_ACTIVE_LOW      = 0,
    parameter FND_DIGIT_US        = 1000,
    parameter FND_SEG_ACTIVE_LOW  = 0,
    parameter FND_SEL_ACTIVE_LOW  = 0,
    parameter FND_S0_LEFT         = 1,
    parameter FND1_SEG_ACTIVE_LOW = 0
)(
    input  wire        clk,
    input  wire [11:0] keypad,
    input  wire [7:0]  dip,
    output wire        servo,
    output wire [3:0]  step,
    output wire [3:0]  led_r,
    output wire [3:0]  led_g,
    output wire [3:0]  led_b,
    output wire        piezo,
    output wire        lcd_rs,
    output wire        lcd_rw,
    output wire        lcd_e,
    output wire [7:0]  lcd_data,
    output wire [7:0]  ar_seg,
    output wire [7:0]  ar_sel,
    output wire [7:0]  seg
);
    wire       rst;
    wire [2:0] house_state;
    wire       door_open;
    wire [3:0] home_floor;
    wire [7:0] car_floor;
    wire       warning;
    wire       confirm_event;
    wire       arrival_event;
    wire       welcome_event;

    smart_apartment_core #(.CLK_FREQ(CLK_FREQ), .KEY_ACTIVE_LOW(KEY_ACTIVE_LOW)) u_core (
        .clk(clk), .keypad(keypad), .dip(dip),
        .house_state(house_state), .door_open(door_open), .home_floor(home_floor),
        .car_floor(car_floor), .car_state(), .warning(warning), .rst(rst),
        .confirm_event(confirm_event), .arrival_event(arrival_event),
        .welcome_event(welcome_event), .car_dir()
    );

    home_top #(.CLK_FREQ(CLK_FREQ)) u_home (
        .clk(clk), .rst(rst), .house_state(house_state), .door_open(door_open),
        .home_floor(home_floor), .warning(warning), .confirm_event(confirm_event),
        .arrival_event(arrival_event), .welcome_event(welcome_event),
        .servo(servo), .step(step), .led_r(led_r), .led_g(led_g), .led_b(led_b),
        .piezo(piezo), .lcd_rs(lcd_rs), .lcd_rw(lcd_rw), .lcd_e(lcd_e), .lcd_data(lcd_data)
    );

    fnd_display #(
        .CLK_FREQ(CLK_FREQ), .FND_DIGIT_US(FND_DIGIT_US),
        .FND_SEG_ACTIVE_LOW(FND_SEG_ACTIVE_LOW), .FND_SEL_ACTIVE_LOW(FND_SEL_ACTIVE_LOW),
        .FND_S0_LEFT(FND_S0_LEFT), .FND1_SEG_ACTIVE_LOW(FND1_SEG_ACTIVE_LOW)
    ) u_fnd (
        .clk(clk), .car_floor(car_floor), .home_floor(home_floor),
        .ar_seg(ar_seg), .ar_sel(ar_sel), .seg(seg)
    );
endmodule
