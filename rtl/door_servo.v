`timescale 1ns / 1ps
`include "sa_params.vh"
module door_servo #(
    parameter CLK_FREQ       = `SA_CLK_FREQ,
    parameter SERVO_FRAME_US = 20000,
    parameter SERVO_CLOSE_US = 700,
    parameter SERVO_OPEN_US  = 1500
)(
    input  wire clk,
    input  wire rst,
    input  wire door_open,
    output reg  servo
);
    localparam [31:0] FRAME_CYC = CLK_FREQ / 1000 * SERVO_FRAME_US / 1000;
    localparam [31:0] CLOSE_CYC = CLK_FREQ / 1000 * SERVO_CLOSE_US / 1000;
    localparam [31:0] OPEN_CYC  = CLK_FREQ / 1000 * SERVO_OPEN_US / 1000;

    reg [31:0] cnt;
    reg [31:0] width;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            cnt   <= 32'd0;
            width <= CLOSE_CYC;
            servo <= 1'b0;
        end else begin
            servo <= (cnt < width);
            if (cnt >= FRAME_CYC - 32'd1) begin
                cnt   <= 32'd0;
                width <= door_open ? OPEN_CYC : CLOSE_CYC;
            end else begin
                cnt <= cnt + 32'd1;
            end
        end
    end
endmodule
