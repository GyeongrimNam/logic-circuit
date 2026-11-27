`timescale 1ns / 1ps

module tb_core_interface;
    `include "tb_util.vh"
    `include "sa_defs.vh"

    localparam SEC = 8;
    localparam DB = 3;

    reg clk = 0;
    reg [11:0] keypad = 0;
    reg [7:0] dip = 8'b1000_0001;   // DIP 8 ON, 우리 집 8층
    wire [2:0] house_state;
    wire [3:0] home_floor, car_state, car_dir;
    wire [7:0] car_floor;
    wire door_open, warning, rst;
    wire confirm_event, arrival_event, welcome_event;
    wire [2:0] events = {confirm_event, arrival_event, welcome_event};

    smart_apartment_core #(.CLK_FREQ(SEC), .DEBOUNCE_CYCLES(DB)) dut (
        .clk(clk), .keypad(keypad), .dip(dip),
        .house_state(house_state), .door_open(door_open), .home_floor(home_floor),
        .car_floor(car_floor), .car_state(car_state), .warning(warning),
        .rst(rst), .confirm_event(confirm_event), .arrival_event(arrival_event),
        .welcome_event(welcome_event), .car_dir(car_dir)
    );

    always #500 clk = ~clk;

    task tick(input integer cycles);
        begin
            repeat (cycles) @(posedge clk);
            #1;
        end
    endtask

    // 공개 포트만 사용해 전원 초기화, 동시 이벤트, 외출과 귀가의 전이 에지를 확인
    initial begin
        tick(12);
        tb_check(rst === 1 && house_state === HS_HOME && door_open === 0 && car_floor === 8'h11 &&
                 car_state === 4'h0 && car_dir === 4'h0 && events === 3'b000 && warning === 0,
                 "I-10 power-on reset holds state, direction and events at their reset values");
        dip[7] = 0;
        tick(5);
        tb_check(rst === 1, "I-10 reset remains high through DIP debounce");
        tick(1);
        tb_check(rst === 0 && home_floor === 4'd8 && car_floor === 8'h11 && events === 3'b000,
                 "I-10 reset release latches home floor before car initialization");
        tick(1);
        // 기본 LFSR seed와 위의 클럭 수에서 외출 승강기 B가 이미 우리 집 층에 있음
        tb_check(car_floor === 8'h81 && car_dir === 4'h0 && events === 3'b000,
                 "I-10 initialized A at 1 and B at 8 without events");

        // 키 입력 후 9번째 상승 에지에 배정 수락 및 즉시 정차
        keypad[KEY_HASH] = 1;
        tick(8);
        tb_check(house_state === HS_HOME && door_open === 0 && events === 3'b000,
                 "I-8 no event before outbound acceptance");
        tick(1);
        keypad[KEY_HASH] = 0;
        tb_check(house_state === HS_PREP_OUT && door_open === 1 && car_state[3:2] === CAR_STOPPED &&
                 car_dir === {DIR_DOWN, DIR_NONE} && events === 3'b110 && warning === 0,
                 "I-9 confirm and arrival occur together on B's immediate pickup edge");
        tick(1);
        tb_check(events === 3'b000 && door_open === 1, "I-9 both pulses clear while the door stays open");
        tick(39);
        tb_check(house_state === HS_AWAY && door_open === 0 && events === 3'b000,
                 "I-8 outbound departure emits no audio event");
        tick(72);  // 8층에서 1층까지 이동 56클럭, 하차 정차 16클럭
        tb_check(car_floor === 8'h11 && car_state === 4'h0 && car_dir === 4'h0 && events === 3'b000,
                 "I-8 outbound dropoff emits no audio event");

        // 두 승강기가 1층 대기 중인 경우 A가 귀가 요청을 수락
        keypad[KEY_0] = 1;
        tick(8);
        tb_check(house_state === HS_AWAY && events === 3'b000, "I-8 no confirm before return acceptance");
        tick(1);
        keypad[KEY_0] = 0;
        tb_check(house_state === HS_RETURNING && door_open === 0 && car_state[1:0] === CAR_STOPPED &&
                 car_dir === {DIR_NONE, DIR_UP} && events === 3'b100,
                 "I-8 return confirmation on A's acceptance, without welcome at floor 1");
        tick(1);
        tb_check(events === 3'b000, "I-8 return confirmation lasts one clock");
        tick(70);  // 수락 후 16클럭 정차 + 56클럭 이동의 마지막 에지 직전
        tb_check(house_state === HS_RETURNING && door_open === 0 && events === 3'b000,
                 "I-8 no welcome before reaching the home floor");
        tick(1);
        tb_check(house_state === HS_HOME && door_open === 1 && car_floor === 8'h18 &&
                 car_state[1:0] === CAR_STOPPED && events === 3'b001,
                 "I-8 welcome on the same edge as HOME and door-open");

        // 귀가 정차 중 DIP Reset을 걸어 공개 신호가 함께 초기화되는지 확인
        dip[7] = 1;
        tick(1);
        tb_check(rst === 0 && events === 3'b000 && door_open === 1, "I-8 welcome lasts one clock");
        tick(4);
        tb_check(rst === 0, "I-10 DIP assertion does not bypass debounce");
        tick(1);
        tb_check(rst === 1 && events === 3'b000 && door_open === 0 && car_dir === 4'h0 &&
                 car_floor === 8'h11 && car_state === 4'h0 && warning === 0,
                 "I-10 reset during return stop clears direction, door and event outputs");
        dip[3] = 1;  // 다음 시나리오의 우리 집 층을 9층으로 설정
        tick(6);
        tb_check(rst === 1 && events === 3'b000 && home_floor === 4'd8,
                 "I-10 no pulse in reset and home floor only updates at release");
        dip[7] = 0;
        tick(7);
        tb_check(rst === 0 && home_floor === 4'd9 && car_floor === 8'h31 &&
                 car_dir === 4'h0 && events === 3'b000,
                 "I-10 second initialization causes no event");

        // 발행 전에 취침 조건이 성립한 외출 요청은 경고 및 확인 없이 폐기
        keypad[KEY_HASH] = 1;
        tick(2);
        dip[4] = 1;
        tick(7);
        keypad[KEY_HASH] = 0;
        tb_check(house_state === HS_SLEEP && events === 3'b000 && warning === 0 && car_dir === 4'h0,
                 "I-8 canceled outbound emits neither confirmation nor warning");
        dip[4] = 0;
        tick(6);

        keypad[KEY_HASH] = 1;
        tick(9);
        keypad[KEY_HASH] = 0;
        tb_check(house_state === HS_PREP_OUT && door_open === 0 && car_dir === {DIR_UP, DIR_NONE} &&
                 events === 3'b100, "I-8 remote outbound starts with confirmation only");
        tick(1);
        tb_check(events === 3'b000, "I-8 outbound confirmation lasts one clock");
        tick(46);  // B가 3층에서 9층까지 이동하는 48클럭의 마지막 에지 직전
        tb_check(door_open === 0 && events === 3'b000, "I-8 no arrival before remote pickup");
        tick(1);
        tb_check(door_open === 1 && car_floor[7:4] === 4'd9 && car_state[3:2] === CAR_STOPPED &&
                 events === 3'b010, "I-8 remote arrival on the pickup edge, without confirmation");
        tick(1);
        tb_check(door_open === 1 && events === 3'b000, "I-8 remote arrival lasts one clock");

        // 유휴 A의 현재 층에서 일반 호출을 받아도 피에조 이벤트는 발생하지 않음
        keypad[KEY_1] = 1;
        tick(9);
        keypad[KEY_1] = 0;
        tb_check(car_state[1:0] === CAR_STOPPED && car_floor[3:0] === 4'd1 &&
                 door_open === 1 && events === 3'b000 && warning === 0,
                 "I-8 normal acceptance and immediate stop do not emit audio events");

        // 외출 수락 예정 에지와 디바운스된 Reset 활성 에지를 겹치게 함
        dip[7] = 1;
        tick(6);
        dip[7] = 0;
        tick(7);
        keypad[KEY_HASH] = 1;
        tick(3);
        dip[7] = 1;
        tick(5);
        tb_check(rst === 0 && house_state === HS_HOME && events === 3'b000,
                 "I-10 no early reset or event before the coincident edge");
        tick(1);
        tb_check(rst === 1 && house_state === HS_HOME && door_open === 0 &&
                 car_dir === 4'h0 && events === 3'b000,
                 "I-10 reset on the acceptance edge suppresses audio pulses");
        tick(7);
        tb_check(rst === 1 && events === 3'b000 && warning === 0,
                 "I-10 no event while reset is held with the key pressed");
        tb_finish;
    end
endmodule
