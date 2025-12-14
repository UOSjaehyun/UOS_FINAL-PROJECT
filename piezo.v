module piezo(
    input clk,
    input rst,
    input alarm_on,
    output reg piezo_out
);
    reg [9:0] tone_cnt;
    reg [19:0] pattern_cnt;
    reg tone_en;
    
    // 1KHz 클럭 기준: 1KHz 톤 (매 클럭마다 토글)
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            tone_cnt <= 0;
            piezo_out <= 0;
        end else if (alarm_on && tone_en) begin
            piezo_out <= ~piezo_out;
        end else begin
            piezo_out <= 0;
        end
    end
    
    // 비프음 패턴: 0.3초 ON, 0.2초 OFF (빠른 경고음)
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            pattern_cnt <= 0;
            tone_en <= 0;
        end else if (alarm_on) begin
            if (tone_en) begin
                if (pattern_cnt >= 300) begin
                    pattern_cnt <= 0;
                    tone_en <= 0;
                end else begin
                    pattern_cnt <= pattern_cnt + 1;
                end
            end else begin
                if (pattern_cnt >= 200) begin
                    pattern_cnt <= 0;
                    tone_en <= 1;
                end else begin
                    pattern_cnt <= pattern_cnt + 1;
                end
            end
        end else begin
            pattern_cnt <= 0;
            tone_en <= 0;
        end
    end

endmodule