`timescale 1ns / 1ps
`include "sa_params.vh"
module lcd_text #(
    parameter CLK_FREQ       = `SA_CLK_FREQ,
    parameter LCD_POWER_US   = 40000,
    parameter LCD_CLEAR_US   = 2000,
    parameter LCD_CMD_US     = 50,
    parameter LCD_E_US       = 1,
    parameter LCD_REFRESH_US = 50000
)(
    input  wire       clk,
    input  wire       rst,
    input  wire [2:0] house_state,
    input  wire [3:0] home_floor,
    output reg        lcd_rs,
    output wire       lcd_rw,
    output reg        lcd_e,
    output reg  [7:0] lcd_data
);
    `include "sa_defs.vh"

    localparam integer POWER_RAW   = CLK_FREQ / 1000 * LCD_POWER_US / 1000;
    localparam integer CLEAR_RAW   = CLK_FREQ / 1000 * LCD_CLEAR_US / 1000;
    localparam integer CMD_RAW     = CLK_FREQ / 1000 * LCD_CMD_US / 1000;
    localparam integer E_RAW       = CLK_FREQ / 1000 * LCD_E_US / 1000;
    localparam integer REFRESH_RAW = CLK_FREQ / 1000 * LCD_REFRESH_US / 1000;

    localparam [31:0] POWER_CYC   = (POWER_RAW   < 1) ? 1 : POWER_RAW;
    localparam [31:0] CLEAR_CYC   = (CLEAR_RAW   < 1) ? 1 : CLEAR_RAW;
    localparam [31:0] CMD_CYC     = (CMD_RAW     < 1) ? 1 : CMD_RAW;
    localparam [31:0] E_CYC       = (E_RAW       < 1) ? 1 : E_RAW;
    localparam [31:0] REFRESH_CYC = (REFRESH_RAW < 1) ? 1 : REFRESH_RAW;

    localparam [2:0] S_POWER = 3'd0,
                     S_SETUP = 3'd1,
                     S_EHIGH = 3'd2,
                     S_WAIT  = 3'd3,
                     S_IDLE  = 3'd4;

    localparam [5:0] IDX_CLEAR = 6'd3,
                     IDX_LINE1 = 6'd4,
                     IDX_LINE2 = 6'd21,
                     IDX_LAST  = 6'd37;

    reg  [2:0]   phase;
    reg  [31:0]  cnt;
    reg  [5:0]   idx;
    reg  [127:0] line1;
    reg  [127:0] line2;
    reg          cur_rs;
    reg  [7:0]   cur_byte;
    wire [5:0]   off1 = idx - 6'd5;
    wire [5:0]   off2 = idx - 6'd22;

    assign lcd_rw = 1'b0;

    always @(*) begin
        line1 = {"SMART HOME  F:", 8'h30 + {4'h0, home_floor}, " "};
        case (house_state)
            HS_HOME:      line2 = "WELCOME HOME    ";
            HS_PREP_OUT:  line2 = "READY TO GO     ";
            HS_AWAY:      line2 = "AWAY MODE       ";
            HS_RETURNING: line2 = "COMING HOME     ";
            HS_SLEEP:     line2 = "SLEEP MODE      ";
            default:      line2 = "                ";
        endcase
    end

    always @(*) begin
        cur_rs   = 1'b0;
        cur_byte = 8'h00;
        case (idx)
            6'd0:      cur_byte = 8'h38;
            6'd1:      cur_byte = 8'h0C;
            6'd2:      cur_byte = 8'h06;
            IDX_CLEAR: cur_byte = 8'h01;
            IDX_LINE1: cur_byte = 8'h80;
            IDX_LINE2: cur_byte = 8'hC0;
            default: begin
                cur_rs = 1'b1;
                if (idx < IDX_LINE2)
                    cur_byte = line1[8 * (15 - off1[3:0]) +: 8];
                else
                    cur_byte = line2[8 * (15 - off2[3:0]) +: 8];
            end
        endcase
    end

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            phase    <= S_POWER;
            cnt      <= 32'd0;
            idx      <= 6'd0;
            lcd_rs   <= 1'b0;
            lcd_e    <= 1'b0;
            lcd_data <= 8'h00;
        end else begin
            case (phase)
                S_POWER: begin
                    if (cnt >= POWER_CYC - 32'd1) begin
                        cnt   <= 32'd0;
                        phase <= S_SETUP;
                    end else begin
                        cnt <= cnt + 32'd1;
                    end
                end
                S_SETUP: begin
                    lcd_rs   <= cur_rs;
                    lcd_data <= cur_byte;
                    lcd_e    <= 1'b0;
                    cnt      <= 32'd0;
                    phase    <= S_EHIGH;
                end
                S_EHIGH: begin
                    if (cnt >= E_CYC) begin
                        lcd_e <= 1'b0;
                        cnt   <= 32'd0;
                        phase <= S_WAIT;
                    end else begin
                        lcd_e <= 1'b1;
                        cnt   <= cnt + 32'd1;
                    end
                end
                S_WAIT: begin
                    if (cnt >= ((idx == IDX_CLEAR) ? CLEAR_CYC : CMD_CYC) - 32'd1) begin
                        cnt <= 32'd0;
                        if (idx == IDX_LAST) begin
                            phase <= S_IDLE;
                        end else begin
                            idx   <= idx + 6'd1;
                            phase <= S_SETUP;
                        end
                    end else begin
                        cnt <= cnt + 32'd1;
                    end
                end
                S_IDLE: begin
                    if (cnt >= REFRESH_CYC - 32'd1) begin
                        cnt   <= 32'd0;
                        idx   <= IDX_LINE1;
                        phase <= S_SETUP;
                    end else begin
                        cnt <= cnt + 32'd1;
                    end
                end
                default: begin
                    phase <= S_POWER;
                    cnt   <= 32'd0;
                    idx   <= 6'd0;
                    lcd_e <= 1'b0;
                end
            endcase
        end
    end
endmodule
