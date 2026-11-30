`timescale 1ns / 1ps
`include "sa_params.vh"
module power_step #(
    parameter CLK_FREQ        = `SA_CLK_FREQ,
    parameter STEP_NORMAL_SPS = 200,
    parameter STEP_SLOW_SPS   = 50
)(
    input  wire       clk,
    input  wire       rst,
    input  wire [2:0] house_state,
    output reg  [3:0] step
);
    `include "sa_defs.vh"

    localparam [31:0] NORMAL_CYC = CLK_FREQ / STEP_NORMAL_SPS;
    localparam [31:0] SLOW_CYC   = CLK_FREQ / STEP_SLOW_SPS;

    reg        run;
    reg [31:0] interval;
    reg [31:0] cnt;
    reg [3:0]  phase;

    always @(*) begin
        case (house_state)
            HS_HOME, HS_PREP_OUT: begin run = 1'b1; interval = NORMAL_CYC; end
            HS_SLEEP:             begin run = 1'b1; interval = SLOW_CYC;   end
            default:              begin run = 1'b0; interval = NORMAL_CYC; end
        endcase
    end

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            cnt   <= 32'd0;
            phase <= 4'b1000;
            step  <= 4'b0000;
        end else begin
            step <= run ? phase : 4'b0000;
            if (!run) begin
                cnt <= 32'd0;
            end else if (cnt >= interval - 32'd1) begin
                cnt   <= 32'd0;
                phase <= {phase[0], phase[3:1]};
            end else begin
                cnt <= cnt + 32'd1;
            end
        end
    end
endmodule
