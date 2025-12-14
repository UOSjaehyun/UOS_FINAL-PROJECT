module lcd_controller(
    input clk,           // 1 kHz 기준
    input rst,
    input [127:0] line1_text,
    input [127:0] line2_text,
    output reg lcd_rs,
    output reg lcd_rw,
    output reg lcd_e,
    output reg [7:0] lcd_data
);
    reg [7:0]  state;
    reg [19:0] delay_cnt;
    reg [3:0]  char_cnt;
    
    localparam INIT_WAIT   = 8'd0;
    localparam FUNC_SET    = 8'd1;
    localparam DISP_ON     = 8'd2;
    localparam DISP_CLR    = 8'd3;
    localparam ENTRY_MODE  = 8'd4;
    localparam LINE1_ADDR  = 8'd5;
    localparam WRITE_LINE1 = 8'd6;
    localparam LINE2_ADDR  = 8'd7;
    localparam WRITE_LINE2 = 8'd8;
    localparam DONE        = 8'd9;
    
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            state     <= INIT_WAIT;
            delay_cnt <= 20'd0;
            char_cnt  <= 4'd0;
            lcd_rs    <= 1'b0;
            lcd_rw    <= 1'b0;
            lcd_e     <= 1'b0;
            lcd_data  <= 8'h00;
        end else begin
            case (state)
                //---------------------------------
                // 초기 대기 (전원 인가 후 약 50ms)
                //---------------------------------
                INIT_WAIT: begin
                    if (delay_cnt < 20'd50) begin   // 50ms @ 1kHz
                        delay_cnt <= delay_cnt + 1;
                    end else begin
                        delay_cnt <= 20'd0;
                        state     <= FUNC_SET;
                    end
                end
                
                //---------------------------------
                // Function Set (0x38)
                //---------------------------------
                FUNC_SET: begin
                    lcd_rs   <= 1'b0;
                    lcd_data <= 8'h38;
                    if (delay_cnt < 20'd2) begin      // E high 약 2ms
                        lcd_e     <= 1'b1;
                        delay_cnt <= delay_cnt + 1;
                    end else if (delay_cnt < 20'd4) begin // E low 약 2ms
                        lcd_e     <= 1'b0;
                        delay_cnt <= delay_cnt + 1;
                    end else begin
                        delay_cnt <= 20'd0;
                        state     <= DISP_ON;
                    end
                end
                
                //---------------------------------
                // Display ON (0x0C)
                //---------------------------------
                DISP_ON: begin
                    lcd_rs   <= 1'b0;
                    lcd_data <= 8'h0C;
                    if (delay_cnt < 20'd2) begin
                        lcd_e     <= 1'b1;
                        delay_cnt <= delay_cnt + 1;
                    end else if (delay_cnt < 20'd4) begin
                        lcd_e     <= 1'b0;
                        delay_cnt <= delay_cnt + 1;
                    end else begin
                        delay_cnt <= 20'd0;
                        state     <= DISP_CLR;
                    end
                end
                
                //---------------------------------
                // Display Clear (0x01)
                //---------------------------------
                DISP_CLR: begin
                    lcd_rs   <= 1'b0;
                    lcd_data <= 8'h01;
                    if (delay_cnt < 20'd2) begin      // E high 2ms
                        lcd_e     <= 1'b1;
                        delay_cnt <= delay_cnt + 1;
                    end else if (delay_cnt < 20'd12) begin // 추가 대기 포함해서 총 ~10ms
                        lcd_e     <= 1'b0;
                        delay_cnt <= delay_cnt + 1;
                    end else begin
                        delay_cnt <= 20'd0;
                        state     <= ENTRY_MODE;
                    end
                end
                
                //---------------------------------
                // Entry Mode Set (0x06)
                //---------------------------------
                ENTRY_MODE: begin
                    lcd_rs   <= 1'b0;
                    lcd_data <= 8'h06;
                    if (delay_cnt < 20'd2) begin
                        lcd_e     <= 1'b1;
                        delay_cnt <= delay_cnt + 1;
                    end else if (delay_cnt < 20'd4) begin
                        lcd_e     <= 1'b0;
                        delay_cnt <= delay_cnt + 1;
                    end else begin
                        delay_cnt <= 20'd0;
                        char_cnt  <= 4'd0;
                        state     <= LINE1_ADDR;
                    end
                end
                
                //---------------------------------
                // Line1 Address Set (0x80)
                //---------------------------------
                LINE1_ADDR: begin
                    lcd_rs   <= 1'b0;
                    lcd_data <= 8'h80;
                    if (delay_cnt < 20'd2) begin
                        lcd_e     <= 1'b1;
                        delay_cnt <= delay_cnt + 1;
                    end else if (delay_cnt < 20'd4) begin
                        lcd_e     <= 1'b0;
                        delay_cnt <= delay_cnt + 1;
                    end else begin
                        delay_cnt <= 20'd0;
                        char_cnt  <= 4'd0;
                        state     <= WRITE_LINE1;
                    end
                end
                
                //---------------------------------
                // Write Line1 (16 chars)
                //---------------------------------
                WRITE_LINE1: begin
                    lcd_rs   <= 1'b1;
                    lcd_data <= line1_text[127 - (char_cnt * 8) -: 8];
                    if (delay_cnt < 20'd2) begin
                        lcd_e     <= 1'b1;
                        delay_cnt <= delay_cnt + 1;
                    end else if (delay_cnt < 20'd4) begin
                        lcd_e     <= 1'b0;
                        delay_cnt <= delay_cnt + 1;
                    end else begin
                        delay_cnt <= 20'd0;
                        if (char_cnt < 4'd15) begin
                            char_cnt <= char_cnt + 1;
                        end else begin
                            char_cnt <= 4'd0;
                            state    <= LINE2_ADDR;
                        end
                    end
                end
                
                //---------------------------------
                // Line2 Address Set (0xC0)
                //---------------------------------
                LINE2_ADDR: begin
                    lcd_rs   <= 1'b0;
                    lcd_data <= 8'hC0;
                    if (delay_cnt < 20'd2) begin
                        lcd_e     <= 1'b1;
                        delay_cnt <= delay_cnt + 1;
                    end else if (delay_cnt < 20'd4) begin
                        lcd_e     <= 1'b0;
                        delay_cnt <= delay_cnt + 1;
                    end else begin
                        delay_cnt <= 20'd0;
                        char_cnt  <= 4'd0;
                        state     <= WRITE_LINE2;
                    end
                end
                
                //---------------------------------
                // Write Line2 (16 chars)
                //---------------------------------
                WRITE_LINE2: begin
                    lcd_rs   <= 1'b1;
                    lcd_data <= line2_text[127 - (char_cnt * 8) -: 8];
                    if (delay_cnt < 20'd2) begin
                        lcd_e     <= 1'b1;
                        delay_cnt <= delay_cnt + 1;
                    end else if (delay_cnt < 20'd4) begin
                        lcd_e     <= 1'b0;
                        delay_cnt <= delay_cnt + 1;
                    end else begin
                        delay_cnt <= 20'd0;
                        if (char_cnt < 4'd15) begin
                            char_cnt <= char_cnt + 1;
                        end else begin
                            state <= DONE;
                        end
                    end
                end
                
                //---------------------------------
                // DONE: 일정 주기로 화면 갱신
                //---------------------------------
                DONE: begin
                    // 약 0.5초마다 전체 라인 다시 써주기
                    if (delay_cnt < 20'd500) begin   // 500ms @ 1kHz
                        delay_cnt <= delay_cnt + 1;
                        lcd_e     <= 1'b0;
                    end else begin
                        delay_cnt <= 20'd0;
                        state     <= LINE1_ADDR;
                    end
                end
            endcase
        end
    end
endmodule
