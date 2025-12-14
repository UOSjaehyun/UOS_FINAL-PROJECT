`timescale 1ns/1ps
module watch(
    input clk, rst,
    input dip1_mode12, dip2_set, dip3_world, dip4_alarm, dip5_stopwatch, dip6_timer,
    input sm2, sm4, sm5, sm6, sm8, sm10, sm12,
    output reg [7:0] seg_data, seg_com,
    output lcd_rs, lcd_rw, lcd_e,
    output [7:0] lcd_data,
    output piezo_out,
    output reg led_r, led_g, led_b
);

localparam TICK_1SEC = 20'd999;
localparam BLINK_HALF = 20'd50;

localparam CITY_SEOUL = 3'd0;
localparam CITY_LONDON = 3'd1;
localparam CITY_ATHENS = 3'd2;
localparam CITY_DUBAI = 3'd3;
localparam CITY_BEIJING = 3'd4;
localparam CITY_SYDNEY = 3'd5;
localparam CITY_NEWYORK = 3'd6;
localparam CITY_LA = 3'd7;

reg blink;
reg [19:0] tick_cnt;
reg [3:0] pwm_cnt;
reg [3:0] ref_r, ref_g, ref_b;

wire is_time_set_active = dip2_set;
wire is_sw_active = dip5_stopwatch && !dip2_set;
wire is_tm_active = dip6_timer && !dip5_stopwatch && !dip2_set;
wire is_world_active = dip3_world && !dip6_timer && !dip5_stopwatch && !dip2_set;
wire is_alarm_active = dip4_alarm && !dip3_world && !dip6_timer && !dip5_stopwatch && !dip2_set;

reg sm2_d1, sm2_d2, sm4_d1, sm4_d2, sm5_d1, sm5_d2;
reg sm6_d1, sm6_d2, sm8_d1, sm8_d2, sm10_d1, sm10_d2, sm12_d1, sm12_d2;

always @(posedge clk or posedge rst) begin
    if (rst) begin
        sm2_d1 <= 0; sm2_d2 <= 0;
        sm4_d1 <= 0; sm4_d2 <= 0;
        sm5_d1 <= 0; sm5_d2 <= 0;
        sm6_d1 <= 0; sm6_d2 <= 0;
        sm8_d1 <= 0; sm8_d2 <= 0;
        sm10_d1 <= 0; sm10_d2 <= 0;
        sm12_d1 <= 0; sm12_d2 <= 0;
    end else begin
        sm2_d1 <= sm2; sm2_d2 <= sm2_d1;
        sm4_d1 <= sm4; sm4_d2 <= sm4_d1;
        sm5_d1 <= sm5; sm5_d2 <= sm5_d1;
        sm6_d1 <= sm6; sm6_d2 <= sm6_d1;
        sm8_d1 <= sm8; sm8_d2 <= sm8_d1;
        sm10_d1 <= sm10; sm10_d2 <= sm10_d1;
        sm12_d1 <= sm12; sm12_d2 <= sm12_d1;
    end
end

wire sm2_edge = sm2_d1 & (~sm2_d2);
wire sm4_edge = sm4_d1 & (~sm4_d2);
wire sm5_edge = sm5_d1 & (~sm5_d2);
wire sm6_edge = sm6_d1 & (~sm6_d2);
wire sm8_edge = sm8_d1 & (~sm8_d2);
wire sm10_edge = sm10_d1 & (~sm10_d2);
wire sm12_edge = sm12_d1 & (~sm12_d2);

reg [5:0] sec_60, min_60, hour_24;
reg [5:0] edit_hour, edit_min;
reg set_pos;
reg prev_set_mode;
reg time_blink_en;

always @(posedge clk or posedge rst) begin
    if (rst) begin
        tick_cnt <= 0;
        sec_60 <= 0; min_60 <= 0; hour_24 <= 0;
        edit_hour <= 0; edit_min <= 0;
        set_pos <= 0;
        prev_set_mode <= 0;
        time_blink_en <= 0;
    end else begin
        prev_set_mode <= dip2_set;
        
        if (dip2_set) begin
            tick_cnt <= 0;
            if (!prev_set_mode) begin
                edit_hour <= hour_24;
                edit_min <= min_60;
                set_pos <= 0;
                time_blink_en <= 1;
            end
            if (sm12_edge) begin
                edit_hour <= 0; edit_min <= 0; set_pos <= 0;
                time_blink_en <= 1;
            end
            if (sm10_edge) begin
                hour_24 <= edit_hour; min_60 <= edit_min; sec_60 <= 0;
                tick_cnt <= 0; time_blink_en <= 0;
            end
            if (time_blink_en) begin
                if (sm4_edge) set_pos <= 0;
                if (sm6_edge) set_pos <= 1;
                if (sm5_edge) begin
                    if (set_pos == 0)
                        edit_hour <= (edit_hour >= 23) ? 0 : edit_hour + 1;
                    else
                        edit_min <= (edit_min >= 59) ? 0 : edit_min + 1;
                end
            end
        end else begin
            time_blink_en <= 0;
            if (tick_cnt >= TICK_1SEC) begin
                tick_cnt <= 0;
                if (sec_60 >= 59) begin
                    sec_60 <= 0;
                    if (min_60 >= 59) begin
                        min_60 <= 0;
                        hour_24 <= (hour_24 >= 23) ? 0 : hour_24 + 1;
                    end else
                        min_60 <= min_60 + 1;
                end else
                    sec_60 <= sec_60 + 1;
            end else
                tick_cnt <= tick_cnt + 1;
        end
    end
end

reg [5:0] al_h [0:4];
reg [5:0] al_m [0:4];
reg [4:0] al_en;
reg [2:0] al_idx;
reg [1:0] alarm_pos;
reg prev_alarm_mode, alarm_blink_en;
reg prev_dip4;

localparam AL_IDLE = 2'd0;
localparam AL_RING = 2'd1;
localparam AL_SNOOZE = 2'd2;

reg [1:0] al_state;
reg [8:0] al_timer;

wire match_trigger = (al_en[0] && hour_24==al_h[0] && min_60==al_m[0]) ||
                     (al_en[1] && hour_24==al_h[1] && min_60==al_m[1]) ||
                     (al_en[2] && hour_24==al_h[2] && min_60==al_m[2]) ||
                     (al_en[3] && hour_24==al_h[3] && min_60==al_m[3]) ||
                     (al_en[4] && hour_24==al_h[4] && min_60==al_m[4]);
wire trigger_pulse = match_trigger && (sec_60 == 0) && (tick_cnt == 0);

integer i;

always @(posedge clk or posedge rst) begin
    if (rst) begin
        for(i=0; i<5; i=i+1) begin
            al_h[i] <= 7; al_m[i] <= 0;
        end
        al_en <= 0;
        al_idx <= 0;
        alarm_pos <= 0;
        prev_alarm_mode <= 0;
        alarm_blink_en <= 0;
        prev_dip4 <= 0;
        al_state <= AL_IDLE;
        al_timer <= 0;
    end else begin
        prev_alarm_mode <= dip4_alarm;
        prev_dip4 <= dip4_alarm;
        
        case (al_state)
            AL_IDLE: begin
                if (trigger_pulse) begin
                    al_state <= AL_RING;
                    al_timer <= 0;
                end
            end
            AL_RING: begin
                if (tick_cnt >= TICK_1SEC) begin
                    al_timer <= al_timer + 1;
                    if (al_timer >= 60) begin
                        al_state <= AL_SNOOZE;
                        al_timer <= 0;
                    end
                end
            end
            AL_SNOOZE: begin
                if (tick_cnt >= TICK_1SEC) begin
                    al_timer <= al_timer + 1;
                    if (al_timer >= 300) begin
                        al_state <= AL_RING;
                        al_timer <= 0;
                    end
                end
            end
        endcase
        
        if (dip4_alarm && sm5_edge && (al_state != AL_IDLE)) begin
            al_state <= AL_IDLE;
            al_timer <= 0;
        end
        
        if (dip4_alarm) begin
            if (!prev_alarm_mode) begin
                al_idx <= 0;
                alarm_pos <= 0;
                alarm_blink_en <= 0;
            end
            if (is_alarm_active) begin
                if (sm2_edge) begin
                    al_idx <= (al_idx == 0) ? 4 : al_idx - 1;
                    alarm_pos <= 0; alarm_blink_en <= 0;
                end
                if (sm8_edge) begin
                    al_idx <= (al_idx == 4) ? 0 : al_idx + 1;
                    alarm_pos <= 0; alarm_blink_en <= 0;
                end
                if (sm4_edge) begin
                    alarm_pos <= (alarm_pos == 0) ? 2 : alarm_pos - 1;
                    alarm_blink_en <= 1;
                end
                if (sm6_edge) begin
                    alarm_pos <= (alarm_pos == 2) ? 0 : alarm_pos + 1;
                    alarm_blink_en <= 1;
                end
                if (sm5_edge && al_state == AL_IDLE) begin
                    alarm_blink_en <= 1;
                    case (alarm_pos)
                        0: al_h[al_idx] <= (al_h[al_idx] >= 23) ? 0 : al_h[al_idx] + 1;
                        1: al_m[al_idx] <= (al_m[al_idx] >= 59) ? 0 : al_m[al_idx] + 1;
                        2: al_en[al_idx] <= ~al_en[al_idx];
                    endcase
                end
                if (sm10_edge) alarm_blink_en <= 0;
                if (sm12_edge) begin
                    al_h[al_idx] <= 7;
                    al_m[al_idx] <= 0;
                    al_en[al_idx] <= 0;
                    alarm_blink_en <= 0;
                    alarm_pos <= 0;
                end
            end
        end
    end
end

reg [5:0] sw_min, sw_sec;
reg [6:0] sw_cs;
reg [3:0] sw_ms_cnt;
reg sw_run;
reg prev_dip5;
reg [31:0] sw_total_cs;
reg [31:0] last_lap_cs;
reg [31:0] lap_mem [0:15];
reg [4:0] lap_count;
reg [4:0] scroll_idx;

always @(posedge clk or posedge rst) begin
    if (rst) begin
        sw_min <= 0; sw_sec <= 0; sw_cs <= 0; sw_ms_cnt <= 0;
        sw_run <= 0;
        prev_dip5 <= 0;
        sw_total_cs <= 0;
        last_lap_cs <= 0;
        lap_count <= 0;
        scroll_idx <= 0;
    end else begin
        prev_dip5 <= dip5_stopwatch;
        if ((!prev_dip5 && dip5_stopwatch) || (prev_dip5 && !dip5_stopwatch)) begin
            sw_run <= 0;
        end
        if (dip5_stopwatch) begin
            if (is_sw_active) begin
                if (sm5_edge) sw_run <= ~sw_run;
                if (sm12_edge) begin
                    sw_run <= 0;
                    sw_min <= 0; sw_sec <= 0; sw_cs <= 0; sw_ms_cnt <= 0;
                    sw_total_cs <= 0;
                    last_lap_cs <= 0;
                    lap_count <= 0;
                    scroll_idx <= 0;
                end
                if (sm10_edge) begin
                    if (lap_count < 16) begin
                        lap_mem[lap_count] <= sw_total_cs - last_lap_cs;
                        last_lap_cs <= sw_total_cs;
                        if (lap_count >= 1)
                            scroll_idx <= lap_count - 1;
                        else
                            scroll_idx <= 0;
                        lap_count <= lap_count + 1;
                    end
                end
                if (sm2_edge) begin
                    if (scroll_idx > 0) scroll_idx <= scroll_idx - 1;
                end
                if (sm8_edge) begin
                    if (lap_count > 1 && scroll_idx < lap_count - 2)
                        scroll_idx <= scroll_idx + 1;
                end
            end
            if (sw_run) begin
                if (sw_ms_cnt >= 4'd9) begin
                    sw_ms_cnt <= 0;
                    sw_total_cs <= sw_total_cs + 1;
                    if (sw_cs >= 99) begin
                        sw_cs <= 0;
                        if (sw_sec >= 59) begin
                            sw_sec <= 0;
                            if (sw_min >= 59) sw_min <= 0;
                            else sw_min <= sw_min + 1;
                        end else
                            sw_sec <= sw_sec + 1;
                    end else
                        sw_cs <= sw_cs + 1;
                end else begin
                    sw_ms_cnt <= sw_ms_cnt + 1;
                end
            end
        end
    end
end

reg [5:0] tm_min, tm_sec;
reg tm_run;
reg tm_ring;
reg tm_pos;
reg tm_blink_en;
reg prev_dip6;

always @(posedge clk or posedge rst) begin
    if (rst) begin
        tm_min <= 0; tm_sec <= 0;
        tm_run <= 0;
        tm_ring <= 0;
        tm_pos <= 0;
        tm_blink_en <= 0;
        prev_dip6 <= 0;
    end else begin
        prev_dip6 <= dip6_timer;
        if (dip6_timer) begin
            if (!prev_dip6) begin
                tm_min <= 0; tm_sec <= 0;
                tm_run <= 0; tm_ring <= 0;
                tm_pos <= 0; tm_blink_en <= 0;
            end
            if (is_tm_active) begin
                if (!tm_run && !tm_ring) begin
                    if (sm4_edge) tm_pos <= 0;
                    if (sm6_edge) tm_pos <= 1;
                    if (sm5_edge) begin
                        if (tm_pos == 0)
                            tm_min <= (tm_min >= 59) ? 0 : tm_min + 1;
                        else
                            tm_sec <= (tm_sec >= 59) ? 0 : tm_sec + 1;
                    end
                    if (sm4_edge || sm6_edge || sm5_edge) tm_blink_en <= 1;
                    if (sm12_edge) begin
                        tm_min <= 0; tm_sec <= 0;
                        tm_pos <= 0; tm_blink_en <= 0;
                    end
                end
                if (sm10_edge) begin
                    if (!tm_ring) begin
                        tm_run <= ~tm_run;
                        tm_blink_en <= 0;
                    end
                end
            end
            if (tm_ring && sm5_edge && dip6_timer) begin
                tm_ring <= 0;
                tm_blink_en <= 0;
            end
            if (tm_run && tick_cnt >= TICK_1SEC) begin
                if (tm_sec > 0) begin
                    tm_sec <= tm_sec - 1;
                end else begin
                    if (tm_min > 0) begin
                        tm_min <= tm_min - 1;
                        tm_sec <= 59;
                    end else begin
                        tm_run <= 0;
                        tm_ring <= 1;
                        tm_blink_en <= 1;
                    end
                end
            end
        end else begin
            tm_run <= 0;
            tm_ring <= 0;
        end
    end
end

assign piezo_out = ( ((al_state == AL_RING) || tm_ring) && (tick_cnt % 250 < 125) ) ? clk : 1'b0;

always @(posedge clk or posedge rst) begin
    if (rst) pwm_cnt <= 4'd0;
    else pwm_cnt <= pwm_cnt + 4'd1;
end

always @(*) begin
    ref_r = 0; ref_g = 0; ref_b = 0;
    if (dip6_timer) begin
        if (tm_ring) begin
            ref_r = blink ? 4'd15 : 4'd0;
        end else if (tm_run) begin
            if (tm_min == 0 && tm_sec <= 10) begin
                ref_r = 4'd15;
            end else if (tm_min == 0 && tm_sec <= 20) begin
                ref_r = 4'd15; ref_g = 4'd6;
            end else begin
                ref_g = 4'd15;
            end
        end
    end else if (dip4_alarm && (al_state == AL_RING)) begin
        ref_r = blink ? 4'd15 : 4'd0;
    end
end

always @(posedge clk or posedge rst) begin
    if (rst) begin
        led_r <= 0; led_g <= 0; led_b <= 0;
    end else begin
        led_r <= (pwm_cnt < ref_r) ? 1'b1 : 1'b0;
        led_g <= (pwm_cnt < ref_g) ? 1'b1 : 1'b0;
        led_b <= (pwm_cnt < ref_b) ? 1'b1 : 1'b0;
    end
end

reg [2:0] current_city, candidate_city;
reg prev_world;

always @(posedge clk or posedge rst) begin
    if (rst) begin
        current_city <= CITY_SEOUL;
        candidate_city <= CITY_SEOUL;
        prev_world <= 0;
    end else begin
        prev_world <= dip3_world;
        if (dip3_world) begin
            if (is_world_active) begin
                if (sm2_edge)
                    candidate_city <= (candidate_city == CITY_SEOUL) ? CITY_LA : candidate_city - 1;
                if (sm8_edge)
                    candidate_city <= (candidate_city == CITY_LA) ? CITY_SEOUL : candidate_city + 1;
                if (sm5_edge)
                    current_city <= candidate_city;
            end
        end else if (prev_world && !dip3_world) begin
            current_city <= CITY_SEOUL;
            candidate_city <= CITY_SEOUL;
        end
    end
end

function signed [7:0] get_offset(input [2:0] city);
    case (city)
        CITY_SEOUL: get_offset = 8'sd0;
        CITY_LONDON: get_offset = -8'sd9;
        CITY_ATHENS: get_offset = -8'sd7;
        CITY_DUBAI: get_offset = -8'sd5;
        CITY_BEIJING: get_offset = -8'sd1;
        CITY_SYDNEY: get_offset = 8'sd1;
        CITY_NEWYORK: get_offset = -8'sd14;
        CITY_LA: get_offset = -8'sd17;
        default: get_offset = 8'sd0;
    endcase
endfunction

function [127:0] get_city_name(input [2:0] city);
    case (city)
        CITY_SEOUL: get_city_name = " SEOUL TIME ";
        CITY_LONDON: get_city_name = " LONDON TIME ";
        CITY_ATHENS: get_city_name = " ATHENS TIME ";
        CITY_DUBAI: get_city_name = " DUBAI TIME ";
        CITY_BEIJING: get_city_name = " BEIJING TIME ";
        CITY_SYDNEY: get_city_name = " SYDNEY TIME ";
        CITY_NEWYORK: get_city_name = " NEW YORK TIME ";
        CITY_LA: get_city_name = "LOS ANGELES TIME";
        default: get_city_name = " SEOUL TIME ";
    endcase
endfunction

function [127:0] get_city_short(input [2:0] city);
    case (city)
        CITY_SEOUL: get_city_short = "> SEOUL ";
        CITY_LONDON: get_city_short = "> LONDON ";
        CITY_ATHENS: get_city_short = "> ATHENS ";
        CITY_DUBAI: get_city_short = "> DUBAI ";
        CITY_BEIJING: get_city_short = "> BEIJING ";
        CITY_SYDNEY: get_city_short = "> SYDNEY ";
        CITY_NEWYORK: get_city_short = "> NEW YORK ";
        CITY_LA: get_city_short = "> LOS ANGELES ";
        default: get_city_short = "> SEOUL ";
    endcase
endfunction

function [127:0] get_lap_text(input [3:0] lap_idx, input [31:0] val_cs);
    reg [31:0] temp_min, temp_sec, temp_cs;
    reg [7:0] c_idx1, c_idx0, c_m1, c_m0, c_s1, c_s0, c_cs1, c_cs0;
    begin
        temp_cs = val_cs % 100;
        temp_sec = (val_cs / 100) % 60;
        temp_min = (val_cs / 6000) % 100;
        c_idx1 = 8'h30 + ((lap_idx + 1) / 10);
        c_idx0 = 8'h30 + ((lap_idx + 1) % 10);
        c_m1 = 8'h30 + (temp_min / 10);
        c_m0 = 8'h30 + (temp_min % 10);
        c_s1 = 8'h30 + (temp_sec / 10);
        c_s0 = 8'h30 + (temp_sec % 10);
        c_cs1 = 8'h30 + (temp_cs / 10);
        c_cs0 = 8'h30 + (temp_cs % 10);
        get_lap_text = {8'h4C, c_idx1, c_idx0, 8'h20, c_m1, c_m0, 8'h3A, c_s1, c_s0, 8'h3A, c_cs1, c_cs0, 8'h20, 8'h20, 8'h20, 8'h20};
    end
endfunction

function [127:0] get_alarm_title(input [2:0] idx);
    case (idx)
        0: get_alarm_title = " SET ALARM 1 ";
        1: get_alarm_title = " SET ALARM 2 ";
        2: get_alarm_title = " SET ALARM 3 ";
        3: get_alarm_title = " SET ALARM 4 ";
        4: get_alarm_title = " SET ALARM 5 ";
        default: get_alarm_title = " SET ALARM 1 ";
    endcase
endfunction

reg [127:0] lcd_line1, lcd_line2;

wire [7:0] alarm_h_ten_char = 8'h30 + (al_h[al_idx] / 10);
wire [7:0] alarm_h_one_char = 8'h30 + (al_h[al_idx] % 10);
wire [7:0] alarm_m_ten_char = 8'h30 + (al_m[al_idx] / 10);
wire [7:0] alarm_m_one_char = 8'h30 + (al_m[al_idx] % 10);
wire [7:0] tm_m_ten_char = 8'h30 + (tm_min / 10);
wire [7:0] tm_m_one_char = 8'h30 + (tm_min % 10);
wire [7:0] tm_s_ten_char = 8'h30 + (tm_sec / 10);
wire [7:0] tm_s_one_char = 8'h30 + (tm_sec % 10);

reg [7:0] c0, c1, c2, c3, c4, c5, c6, c7, c8, c9, c10, c11, c12, c13, c14, c15;

always @(*) begin
    if (dip2_set) begin
        lcd_line1 = " SET TIME ";
        lcd_line2 = " EDIT MODE... ";
    end else if (dip5_stopwatch) begin
        if (lap_count == 0) begin
            lcd_line1 = " LAP TIMES ";
            lcd_line2 = " ";
        end else begin
            lcd_line1 = get_lap_text(scroll_idx, lap_mem[scroll_idx]);
            if (scroll_idx + 1 < lap_count)
                lcd_line2 = get_lap_text(scroll_idx + 1, lap_mem[scroll_idx + 1]);
            else
                lcd_line2 = " ";
        end
    end else if (dip6_timer) begin
        lcd_line1 = " TIMER MODE ";
        c0=32; c1=32; c2=32; c3=32; c4=32;
        c5=tm_m_ten_char; c6=tm_m_one_char;
        c7=58; c8=tm_s_ten_char; c9=tm_s_one_char;
        c10=32; c11=32; c12=32; c13=32; c14=32; c15=32;
        if (!tm_run && tm_blink_en && !blink) begin
            if (tm_pos == 0) begin c5=95; c6=95; end
            if (tm_pos == 1) begin c8=95; c9=95; end
        end
        lcd_line2 = {c0,c1,c2,c3,c4,c5,c6,c7,c8,c9,c10,c11,c12,c13,c14,c15};
    end else if (dip3_world) begin
        lcd_line1 = get_city_name(current_city);
        lcd_line2 = get_city_short(candidate_city);
    end else if (dip4_alarm) begin
        lcd_line1 = get_alarm_title(al_idx);
        c0=32;
        c1=alarm_h_ten_char; c2=alarm_h_one_char;
        c3=58;
        c4=alarm_m_ten_char; c5=alarm_m_one_char;
        c6=32; c7=32;
        c8=8'h4F; c9=al_en[al_idx] ? 78 : 70;
        c10=al_en[al_idx] ? 32 : 70;
        c11=32; c12=32; c13=32; c14=32; c15=32;
        if (!blink && alarm_blink_en) begin
            if (alarm_pos == 0) begin c1=95; c2=95; end
            if (alarm_pos == 1) begin c4=95; c5=95; end
            if (alarm_pos == 2) begin c8=95; c9=95; c10=95; end
        end
        lcd_line2 = {c0, c1, c2, c3, c4, c5, c6, c7, c8, c9, c10, c11, c12, c13, c14, c15};
    end else begin
        lcd_line1 = " ";
        lcd_line2 = " ";
    end
end

lcd_controller u_lcd(
    .clk(clk),
    .rst(rst),
    .line1_text(lcd_line1),
    .line2_text(lcd_line2),
    .lcd_rs(lcd_rs),
    .lcd_rw(lcd_rw),
    .lcd_e(lcd_e),
    .lcd_data(lcd_data)
);

reg signed [7:0] t;
reg [5:0] dispH24, dispH, dispM, dispS;
reg is_pm;

always @(*) begin
    if (dip2_set) begin
        dispH24 = edit_hour;
        dispM = edit_min;
        dispS = sec_60;
    end else if (dip5_stopwatch) begin
        dispH24 = sw_min;
        dispM = sw_sec;
        dispS = sw_cs;
    end else if (dip6_timer) begin
        dispH24 = tm_min;
        dispM = tm_sec;
        dispS = 6'd0;
    end else if (dip3_world) begin
        t = $signed({2'b00, hour_24}) + get_offset(current_city);
        if (t < 0) t = t + 24;
        else if (t >= 24) t = t - 24;
        dispH24 = t[5:0];
        dispM = min_60;
        dispS = sec_60;
    end else if (dip4_alarm) begin
        dispH24 = hour_24;
        dispM = min_60;
        dispS = sec_60;
    end else begin
        dispH24 = hour_24;
        dispM = min_60;
        dispS = sec_60;
    end
    
    if (!dip1_mode12 || dip5_stopwatch || dip6_timer) begin
        dispH = dispH24;
        is_pm = 0;
    end else begin
        if (dispH24 == 0) begin
            dispH = 12;
            is_pm = 0;
        end else if (dispH24 < 12) begin
            dispH = dispH24;
            is_pm = 0;
        end else if (dispH24 == 12) begin
            dispH = 12;
            is_pm = 1;
        end else begin
            dispH = dispH24 - 12;
            is_pm = 1;
        end
    end
end

wire [3:0] h_ten = dispH / 10;
wire [3:0] h_one = dispH % 10;
wire [3:0] m_ten = dispM / 10;
wire [3:0] m_one = dispM % 10;
wire [3:0] s_ten = dispS / 10;
wire [3:0] s_one = dispS % 10;

wire [7:0] seg_h_ten, seg_h_one, seg_m_ten, seg_m_one, seg_s_ten, seg_s_one;

seg_decoder uh1(h_ten, seg_h_ten);
seg_decoder uh2(h_one, seg_h_one);
seg_decoder um1(m_ten, seg_m_ten);
seg_decoder um2(m_one, seg_m_one);
seg_decoder us1(s_ten, seg_s_ten);
seg_decoder us2(s_one, seg_s_one);

reg [2:0] s_cnt;
reg [19:0] bc;

wire alarm_active = dip4_alarm && alarm_blink_en && is_alarm_active;
wire timer_active = dip6_timer && tm_blink_en && (!tm_run || tm_ring) && is_tm_active;

always @(posedge clk or posedge rst) begin
    if (rst) s_cnt <= 0;
    else s_cnt <= s_cnt + 1;
end

always @(posedge clk or posedge rst) begin
    if (rst) begin
        bc <= 0;
        blink <= 1;
    end else if (time_blink_en || alarm_active || timer_active) begin
        if (bc >= BLINK_HALF) begin
            bc <= 0;
            blink <= ~blink;
        end else
            bc <= bc + 1;
    end else begin
        bc <= 0;
        blink <= 1;
    end
end

always @(posedge clk or posedge rst) begin
    if (rst)
        seg_com <= 8'hFF;
    else begin
        case (s_cnt)
            3'd0: seg_com <= 8'b0111_1111;
            3'd1: seg_com <= 8'b1011_1111;
            3'd2: seg_com <= 8'b1101_1111;
            3'd3: seg_com <= 8'b1110_1111;
            3'd4: seg_com <= 8'b1111_0111;
            3'd5: seg_com <= 8'b1111_1011;
            3'd6: seg_com <= 8'b1111_1101;
            default: seg_com <= 8'hFF;
        endcase
    end
end

always @(posedge clk or posedge rst) begin
    if (rst)
        seg_data <= 8'h00;
    else begin
        case (s_cnt)
            3'd0: seg_data <= seg_s_one;
            3'd1: seg_data <= seg_s_ten;
            3'd2: begin
                if (dip2_set && time_blink_en && set_pos == 1 && !blink)
                    seg_data <= 0;
                else
                    seg_data <= seg_m_one;
            end
            3'd3: begin
                if (dip2_set && time_blink_en && set_pos == 1 && !blink)
                    seg_data <= 0;
                else
                    seg_data <= seg_m_ten;
            end
            3'd4: begin
                if (dip2_set && time_blink_en && set_pos == 0 && !blink)
                    seg_data <= 0;
                else
                    seg_data <= seg_h_one;
            end
            3'd5: begin
                if (dip2_set && time_blink_en && set_pos == 0 && !blink)
                    seg_data <= 0;
                else
                    seg_data <= seg_h_ten;
            end
            3'd6: begin
                if (!dip5_stopwatch && !dip6_timer && dip1_mode12)
                    seg_data <= is_pm ? 8'b1100_1110 : 8'b1110_1110;
                else
                    seg_data <= 8'h00;
            end
            default: seg_data <= 8'h00;
        endcase
    end
end

endmodule