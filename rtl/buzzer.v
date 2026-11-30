`timescale 1ns / 1ps
`include "sa_params.vh"
module buzzer #(
    parameter CLK_FREQ         = `SA_CLK_FREQ,
    parameter NOTE_C4_CHZ      = 26163,
    parameter NOTE_E4_CHZ      = 32963,
    parameter NOTE_G4_CHZ      = 39200,
    parameter NOTE_C5_CHZ      = 52325,
    parameter BEEP_CONFIRM_MS  = 100,
    parameter BEEP_WARN_MS     = 150,
    parameter BEEP_WARN_GAP_MS = 100,
    parameter BEEP_ARRIVE_MS   = 200,
    parameter BEEP_WELCOME_MS  = 150
)(
    input  wire       clk,
    input  wire       rst,
    input  wire [2:0] house_state,
    input  wire       warning,
    input  wire       confirm_event,
    input  wire       arrival_event,
    input  wire       welcome_event,
    output reg        piezo
);
    `include "sa_defs.vh"

    localparam [31:0] HALF_C4 = (CLK_FREQ * 100 + NOTE_C4_CHZ) / (2 * NOTE_C4_CHZ);
    localparam [31:0] HALF_E4 = (CLK_FREQ * 100 + NOTE_E4_CHZ) / (2 * NOTE_E4_CHZ);
    localparam [31:0] HALF_G4 = (CLK_FREQ * 100 + NOTE_G4_CHZ) / (2 * NOTE_G4_CHZ);
    localparam [31:0] HALF_C5 = (CLK_FREQ * 100 + NOTE_C5_CHZ) / (2 * NOTE_C5_CHZ);

    localparam [31:0] CONFIRM_CYC  = CLK_FREQ / 1000 * BEEP_CONFIRM_MS;
    localparam [31:0] WARN_CYC     = CLK_FREQ / 1000 * BEEP_WARN_MS;
    localparam [31:0] WARN_GAP_CYC = CLK_FREQ / 1000 * BEEP_WARN_GAP_MS;
    localparam [31:0] ARRIVE_CYC   = CLK_FREQ / 1000 * BEEP_ARRIVE_MS;
    localparam [31:0] WELCOME_CYC  = CLK_FREQ / 1000 * BEEP_WELCOME_MS;

    localparam [1:0] SND_CONFIRM = 2'd0,
                     SND_WARN    = 2'd1,
                     SND_ARRIVE  = 2'd2,
                     SND_WELCOME = 2'd3;

    reg  [2:0]  prev_state;
    reg         start;
    reg  [1:0]  start_id;
    reg         playing;
    reg         in_gap;
    reg  [1:0]  cur_id;
    reg  [1:0]  idx;
    reg  [31:0] dur_cnt;
    reg  [31:0] tone_cnt;
    reg  [31:0] t_half;
    reg  [31:0] t_on;
    reg  [31:0] t_off;
    reg         t_last;

    wire sleep_toggle = ((prev_state == HS_HOME)  && (house_state == HS_SLEEP)) ||
                        ((prev_state == HS_SLEEP) && (house_state == HS_HOME));

    always @(*) begin
        start    = 1'b1;
        start_id = SND_CONFIRM;
        if (welcome_event)
            start_id = SND_WELCOME;
        else if (arrival_event)
            start_id = SND_ARRIVE;
        else if (warning)
            start_id = SND_WARN;
        else if (confirm_event || sleep_toggle)
            start_id = SND_CONFIRM;
        else
            start = 1'b0;
    end

    always @(*) begin
        t_half = HALF_G4;
        t_on   = CONFIRM_CYC;
        t_off  = 32'd0;
        t_last = 1'b1;
        case (cur_id)
            SND_CONFIRM: begin
                t_half = HALF_G4;
                t_on   = CONFIRM_CYC;
                t_off  = 32'd0;
                t_last = 1'b1;
            end
            SND_WARN: begin
                t_half = HALF_C4;
                t_on   = WARN_CYC;
                t_off  = (idx == 2'd2) ? 32'd0 : WARN_GAP_CYC;
                t_last = (idx == 2'd2);
            end
            SND_ARRIVE: begin
                t_half = (idx == 2'd0) ? HALF_E4 : HALF_C4;
                t_on   = ARRIVE_CYC;
                t_off  = 32'd0;
                t_last = (idx == 2'd1);
            end
            default: begin
                case (idx)
                    2'd0:    t_half = HALF_C4;
                    2'd1:    t_half = HALF_E4;
                    2'd2:    t_half = HALF_G4;
                    default: t_half = HALF_C5;
                endcase
                t_on   = WELCOME_CYC;
                t_off  = 32'd0;
                t_last = (idx == 2'd3);
            end
        endcase
    end

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            prev_state <= HS_HOME;
            playing    <= 1'b0;
            in_gap     <= 1'b0;
            cur_id     <= SND_CONFIRM;
            idx        <= 2'd0;
            dur_cnt    <= 32'd0;
            tone_cnt   <= 32'd0;
            piezo      <= 1'b0;
        end else begin
            prev_state <= house_state;
            if (start) begin
                playing  <= 1'b1;
                in_gap   <= 1'b0;
                cur_id   <= start_id;
                idx      <= 2'd0;
                dur_cnt  <= 32'd0;
                tone_cnt <= 32'd0;
                piezo    <= 1'b0;
            end else if (playing) begin
                if (in_gap) begin
                    if (dur_cnt >= t_off - 32'd1) begin
                        dur_cnt <= 32'd0;
                        in_gap  <= 1'b0;
                        if (t_last)
                            playing <= 1'b0;
                        else
                            idx <= idx + 2'd1;
                    end else begin
                        dur_cnt <= dur_cnt + 32'd1;
                    end
                end else begin
                    if (dur_cnt >= t_on - 32'd1) begin
                        dur_cnt  <= 32'd0;
                        tone_cnt <= 32'd0;
                        piezo    <= 1'b0;
                        if (t_off != 32'd0)
                            in_gap <= 1'b1;
                        else if (t_last)
                            playing <= 1'b0;
                        else
                            idx <= idx + 2'd1;
                    end else begin
                        dur_cnt <= dur_cnt + 32'd1;
                        if (tone_cnt >= t_half - 32'd1) begin
                            tone_cnt <= 32'd0;
                            piezo    <= ~piezo;
                        end else begin
                            tone_cnt <= tone_cnt + 32'd1;
                        end
                    end
                end
            end
        end
    end
endmodule
