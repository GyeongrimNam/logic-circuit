`timescale 1ns / 1ps
`include "sa_params.vh"
module home_standalone_top #(
    parameter CLK_FREQ        = `SA_CLK_FREQ,
    parameter DEBOUNCE_CYCLES = CLK_FREQ / 100,
    parameter KEY_ACTIVE_LOW  = 0
)(
    input  wire       clk,
    input  wire [4:0] key,
    input  wire [7:0] dip,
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
    wire [4:0] key_raw = key ^ {5{KEY_ACTIVE_LOW != 0}};
    wire [4:0] key_db;
    wire [4:0] key_pulse;
    wire [7:0] dip_db;

    genvar g;
    generate
        for (g = 0; g < 5; g = g + 1) begin : g_key
            sync_debounce #(.DEBOUNCE_CYCLES(DEBOUNCE_CYCLES)) u_db (
                .clk(clk), .din(key_raw[g]), .dout(key_db[g]));
            trigger u_trg (.clk(clk), .rst(1'b0), .d_in(key_db[g]), .pulse(key_pulse[g]));
        end
        for (g = 0; g < 8; g = g + 1) begin : g_dip
            sync_debounce #(.DEBOUNCE_CYCLES(DEBOUNCE_CYCLES)) u_db (
                .clk(clk), .din(dip[g]), .dout(dip_db[g]));
        end
    endgenerate

    reg [3:0] por_cnt = 4'd0;
    reg       rst     = 1'b1;
    reg       door_open;

    always @(posedge clk) begin
        if (por_cnt != 4'hF)
            por_cnt <= por_cnt + 4'd1;
        rst <= (por_cnt != 4'hF) || dip_db[7];
    end

    always @(posedge clk or posedge rst) begin
        if (rst)
            door_open <= 1'b0;
        else if (key_pulse[4])
            door_open <= ~door_open;
    end

    home_top #(.CLK_FREQ(CLK_FREQ)) u_home (
        .clk(clk), .rst(rst),
        .house_state({dip_db[4], dip_db[5], dip_db[6]}),
        .door_open(door_open),
        .home_floor({dip_db[0], dip_db[1], dip_db[2], dip_db[3]}),
        .warning(key_pulse[1]), .confirm_event(key_pulse[0]),
        .arrival_event(key_pulse[2]), .welcome_event(key_pulse[3]),
        .servo(servo), .step(step), .led_r(led_r), .led_g(led_g), .led_b(led_b),
        .piezo(piezo), .lcd_rs(lcd_rs), .lcd_rw(lcd_rw), .lcd_e(lcd_e), .lcd_data(lcd_data)
    );
endmodule
