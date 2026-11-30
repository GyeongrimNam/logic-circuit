`timescale 1ns / 1ps
`include "sa_params.vh"
// 핵심 제어부: input_ctrl + dispatcher + elevator_car x NUM_CARS + house_ctrl 연결 (출력 장치 제외)
//   출력 장치 제어부는 이 모듈의 상태 출력을 사용하며 smart_apartment_top에서 연결 예정(보류)
//   NUM_CARS는 2만 지원 (init_floor_a, init_floor_b)
module smart_apartment_core #(
    parameter NUM_FLOORS         = `SA_NUM_FLOORS,
    parameter FLOOR_W            = $clog2(NUM_FLOORS + 1),
    parameter CLK_FREQ           = `SA_CLK_FREQ,
    parameter DEBOUNCE_CYCLES    = CLK_FREQ / 100,
    parameter LFSR_SEED          = `SA_LFSR_SEED,
    parameter KEY_ACTIVE_LOW     = 0,
    parameter MOVE_TIME          = `SA_MOVE_TIME,
    parameter NORMAL_STOP_TIME   = `SA_NORMAL_STOP_TIME,
    parameter OUTBOUND_STOP_TIME = `SA_OUTBOUND_STOP_TIME,
    parameter RETURN_STOP_TIME   = `SA_RETURN_STOP_TIME,
    parameter ARRIVAL_STOP_TIME  = `SA_ARRIVAL_STOP_TIME,
    parameter TIME_W             = `SA_TIME_W,
    parameter ETA_W              = `SA_ETA_W
)(
    input  wire                  clk,
    input  wire [11:0]           keypad,
    input  wire [7:0]            dip,
    output wire [2:0]            house_state,
    output wire                  door_open,
    output wire [FLOOR_W-1:0]    home_floor,
    output wire [2*FLOOR_W-1:0]  car_floor,        // {B, A}
    output wire [3:0]            car_state,        // {B, A}
    output wire                  warning,
    output wire                  rst,
    output reg                   confirm_event,
    output reg                   arrival_event,
    output reg                   welcome_event,
    output wire [3:0]            car_dir          // {B, A}
);
    `include "sa_defs.vh"
    localparam NUM_CARS = 2;
    localparam CAR_W    = 1;

    // ===== 입력 처리 =====
    wire                init_valid, sleep_req;
    wire [FLOOR_W-1:0]  init_floor_a, init_floor_b;
    wire [11:0]         key_trigger;

    input_ctrl #(.CLK_FREQ(CLK_FREQ), .DEBOUNCE_CYCLES(DEBOUNCE_CYCLES), .LFSR_SEED(LFSR_SEED),
                 .NUM_FLOORS(NUM_FLOORS), .FLOOR_W(FLOOR_W), .KEY_ACTIVE_LOW(KEY_ACTIVE_LOW))
    u_in (.clk(clk), .keypad(keypad), .dip(dip), .rst(rst), .home_floor(home_floor),
          .init_floor_a(init_floor_a), .init_floor_b(init_floor_b), .init_valid(init_valid),
          .sleep_req(sleep_req), .key_trigger(key_trigger));

    // ===== 차량 버스, 배정 =====
    wire [NUM_CARS*FLOOR_W-1:0]    car_floor_w;
    wire [NUM_CARS*2-1:0]          car_state_w, car_dir_w, car_ctype_w, car_phase_w, car_ect_w;
    wire [NUM_CARS*NUM_FLOORS-1:0] car_pending_w;
    wire [NUM_CARS*TIME_W-1:0]     car_remaining_w;
    wire [NUM_CARS-1:0]            car_accept_w, ev_pickup_w, ev_depart_w, ev_dest_w, ev_done_w;

    wire                  assign_valid;
    wire [CAR_W-1:0]      assign_car;
    wire [FLOOR_W-1:0]    pickup_floor, destination_floor;
    wire [1:0]            call_type;
    wire                  return_ready, outbound_ready;
    wire [2:0]            hs;
    wire [NUM_FLOORS-1:0] unassigned_calls;

    dispatcher #(.NUM_FLOORS(NUM_FLOORS), .FLOOR_W(FLOOR_W), .NUM_CARS(NUM_CARS), .CAR_W(CAR_W),
                 .MOVE_TIME(MOVE_TIME), .NORMAL_STOP_TIME(NORMAL_STOP_TIME),
                 .OUTBOUND_STOP_TIME(OUTBOUND_STOP_TIME), .RETURN_STOP_TIME(RETURN_STOP_TIME),
                 .ARRIVAL_STOP_TIME(ARRIVAL_STOP_TIME), .TIME_W(TIME_W), .ETA_W(ETA_W))
    u_disp (.clk(clk), .rst(rst), .key_trigger(key_trigger), .home_floor(home_floor),
            .outbound_ready(outbound_ready), .return_ready(return_ready), .house_state(hs),
            .car_floor(car_floor_w), .car_state(car_state_w), .car_dir(car_dir_w),
            .car_pending(car_pending_w), .car_remaining(car_remaining_w),
            .car_call_type(car_ctype_w), .car_phase(car_phase_w), .assign_accept(car_accept_w),
            .assign_valid(assign_valid), .assign_car(assign_car), .pickup_floor(pickup_floor),
            .destination_floor(destination_floor), .call_type(call_type), .warning(warning),
            .unassigned_calls(unassigned_calls));

    genvar g;
    generate
        for (g = 0; g < NUM_CARS; g = g + 1) begin : g_car
            wire [1:0] ect;
            wire       pe, de, ds, td;
            elevator_car #(.NUM_FLOORS(NUM_FLOORS), .FLOOR_W(FLOOR_W), .CLK_FREQ(CLK_FREQ),
                           .MOVE_TIME(MOVE_TIME), .NORMAL_STOP_TIME(NORMAL_STOP_TIME),
                           .OUTBOUND_STOP_TIME(OUTBOUND_STOP_TIME), .RETURN_STOP_TIME(RETURN_STOP_TIME),
                           .ARRIVAL_STOP_TIME(ARRIVAL_STOP_TIME), .TIME_W(TIME_W), .ETA_W(ETA_W))
            u_car (.clk(clk), .rst(rst),
                   .init_floor((g == 0) ? init_floor_a : init_floor_b), .init_valid(init_valid),
                   .assign_valid(assign_valid && (assign_car == g)),
                   .pickup_floor(pickup_floor), .destination_floor(destination_floor),
                   .call_type(call_type),
                   .current_floor(car_floor_w[g*FLOOR_W +: FLOOR_W]),
                   .state(car_state_w[g*2 +: 2]), .direction(car_dir_w[g*2 +: 2]),
                   .pending_calls(car_pending_w[g*NUM_FLOORS +: NUM_FLOORS]),
                   .remaining_time(car_remaining_w[g*TIME_W +: TIME_W]),
                   .active_call_type(car_ctype_w[g*2 +: 2]), .phase(car_phase_w[g*2 +: 2]),
                   .assign_accept(car_accept_w[g]),
                   .pickup_event(pe), .depart_event(de), .destination_event(ds), .trip_done(td),
                   .event_call_type(ect));
            // 외출·귀가 운행의 이벤트만 집 상태로 전달 (일반 호출 이벤트 제외)
            wire special = (ect == CT_OUTBOUND) || (ect == CT_RETURN);
            assign ev_pickup_w[g] = pe & special;
            assign ev_depart_w[g] = de & special;
            assign ev_dest_w[g]   = ds & special;
            assign ev_done_w[g]   = td & special;
            assign car_ect_w[g*2 +: 2] = ((pe | de | ds | td) && special) ? ect : CT_NONE;
        end
    endgenerate

    // 특수 운행은 동시에 1개뿐이므로(scheduling.md 8.2) 차량별 이벤트를 OR로 합침
    reg [1:0] house_ct;
    integer i;
    always @(*) begin
        house_ct = CT_NONE;
        for (i = 0; i < NUM_CARS; i = i + 1) house_ct = house_ct | car_ect_w[i*2 +: 2];
    end

    wire any_accept     = |car_accept_w;
    wire outbound_accept = any_accept && (call_type == CT_OUTBOUND);
    wire return_accept   = any_accept && (call_type == CT_RETURN);

    // 출력 장치용 이벤트는 상태 전이와 같은 에지에 등록하고 독립 펄스로 전달
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            confirm_event <= 1'b0;
            arrival_event <= 1'b0;
            welcome_event <= 1'b0;
        end else begin
            confirm_event <= outbound_accept || return_accept;
            arrival_event <= (house_ct == CT_OUTBOUND) && (|ev_pickup_w);
            welcome_event <= (house_ct == CT_RETURN) && (|ev_dest_w);
        end
    end

    house_ctrl u_house (.clk(clk), .rst(rst), .sleep_req(sleep_req),
                        .outbound_accept(outbound_accept), .return_accept(return_accept),
                        .pickup_event(|ev_pickup_w), .depart_event(|ev_depart_w),
                        .destination_event(|ev_dest_w), .trip_done(|ev_done_w),
                        .call_type(house_ct), .house_state(hs), .door_open(door_open),
                        .return_ready(return_ready), .outbound_ready(outbound_ready));

    assign house_state = hs;
    assign car_floor   = car_floor_w;
    assign car_state   = car_state_w;
    assign car_dir     = car_dir_w;
endmodule
