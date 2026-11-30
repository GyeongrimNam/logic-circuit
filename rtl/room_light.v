`timescale 1ns / 1ps
module room_light (
    input  wire [2:0] house_state,
    output reg  [3:0] led_r,
    output reg  [3:0] led_g,
    output reg  [3:0] led_b
);
    `include "sa_defs.vh"

    always @(*) begin
        case (house_state)
            HS_HOME, HS_PREP_OUT: begin led_r = 4'b1111; led_g = 4'b1111; led_b = 4'b1111; end
            HS_SLEEP:             begin led_r = 4'b0001; led_g = 4'b0001; led_b = 4'b0000; end
            default:              begin led_r = 4'b0000; led_g = 4'b0000; led_b = 4'b0000; end
        endcase
    end
endmodule
