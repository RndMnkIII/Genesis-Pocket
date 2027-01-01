// SPDX-License-Identifier: GPL-3.0-or-later
// Analogizer: two PlayStation pads on the SNAC port, digital or DualShock, one on each ATT.
//
// Written from the protocol (psx-spx, "Controllers and Memory Cards") in the way of RndMnkIII's
// snac_psx_multitap.sv and guncon_sio.sv. It takes the place of analogizer_psx.sv and
// dualshock_controller.v, whose licence is for non-commercial use only and can't go in a
// GPL core.
//
// A transfer: ATT low, then 01h, 42h, 00h and 00h to the end while the pad answers FFh, its
// ID, 5Ah, two bytes of buttons (low: pressed) and, with sticks, four of axes: right X,
// right Y, left X, left Y. The ID's low digit is the number of 16-bit words after the 5Ah.
// Least significant bit first; the clock rests high, data changes on its fall and is taken
// on its rise. The pad pulls ACK low after each byte but the last; one that isn't heard is
// waited for ACK_US and the transfer goes on, so an adapter with no ACK line works too.
//
// Each port is read about every 2 x POLL_US. A pad's word stays through MISS bad answers
// in a row, so a glitch lets nothing go.
//
// key[15:0] is in the Pocket's order: up, down, left, right, A circle, B cross, X triangle,
// Y square, L1, R1, L2, R2, L3, R3, select, start. joy is {right Y, right X, left Y, left X},
// 80h at rest. With stick_dirs the left stick moves the D-pad too.
`default_nettype none
module anz_psx #(
    parameter integer CLK_HZ  = 27_000_000,
    parameter integer POLL_US = 1500,
    parameter integer ACK_US  = 100,
    parameter integer MISS    = 4
)(
    input  wire        clk,
    input  wire        ena,
    input  wire        fast,            // 250 kHz; 125 without
    input  wire        stick_dirs,
    output reg         sck = 1'b1, cmd = 1'b1, att1_n = 1'b1, att2_n = 1'b1,
    input  wire        dat, ack_n,
    output wire [15:0] key1, key2,
    output wire [31:0] joy1, joy2
);
    localparam integer US    = CLK_HZ / 1_000_000;
    localparam integer HALF  = CLK_HZ / 500_000;       // at 250 kHz
    localparam integer SEL   = 30 * US;                // ATT to the first bit, and the last to ATT
    localparam integer GAP   = 6 * US;                 // ACK's end to the next byte
    localparam integer ACKTO = ACK_US * US;
    localparam integer POLL  = POLL_US * US;

    localparam [2:0] S_IDLE = 3'd0, S_SEL = 3'd1, S_LOW = 3'd2, S_HIGH = 3'd3,
                     S_ACK = 3'd4, S_GAP = 3'd5, S_END = 3'd6;
    reg  [2:0]  st = S_IDLE;
    reg  [17:0] t = 18'd0;
    reg  [2:0]  b = 3'd0;
    reg  [3:0]  n = 4'd0;
    reg  [3:0]  last = 4'd2;
    reg  [7:0]  sh = 8'd0;
    reg         port = 1'b0, good = 1'b0, analog = 1'b0;
    reg  [15:0] btn = 16'd0;            // as they come, low: pressed
    reg  [31:0] axes = 32'h80808080;    // {left Y, left X, right Y, right X}
    reg  [1:0]  dat_s = 2'b11, ack_s = 2'b11;
    reg         ack_low = 1'b0;

    reg  [15:0] btn_r [0:1];            // high: pressed
    reg  [31:0] axes_r [0:1];
    reg  [2:0]  miss [0:1];
    initial begin
        btn_r[0] = 16'd0; btn_r[1] = 16'd0;
        axes_r[0] = 32'h80808080; axes_r[1] = 32'h80808080;
        miss[0] = 3'd0; miss[1] = 3'd0;
    end

    wire [17:0] half = fast ? 18'(HALF - 1) : 18'(2 * HALF - 1);
    wire [7:0]  tx   = (n == 4'd0) ? 8'h01 : (n == 4'd1) ? 8'h42 : 8'h00;
    // a pad is 41h, or 53h or 73h with its sticks on
    wire        is_dig = sh == 8'h41, is_ana = sh == 8'h53 || sh == 8'h73;

    always @(posedge clk) begin
        dat_s <= {dat_s[0], dat};
        ack_s <= {ack_s[0], ack_n};
        t     <= t + 18'd1;
        if (!ena) begin
            st <= S_IDLE; t <= 18'd0; port <= 1'b0;
            {sck, cmd, att1_n, att2_n} <= 4'hF;
            btn_r[0] <= 16'd0; btn_r[1] <= 16'd0;
            axes_r[0] <= 32'h80808080; axes_r[1] <= 32'h80808080;
        end else case (st)
            S_IDLE: if (t == 18'(POLL)) begin
                att1_n <= port; att2_n <= ~port;
                n <= 4'd0; b <= 3'd0; last <= 4'd2; good <= 1'b0; analog <= 1'b0;
                axes <= 32'h80808080;
                t <= 18'd0; st <= S_SEL;
            end
            S_SEL: if (t == 18'(SEL)) begin
                sck <= 1'b0; cmd <= tx[0]; t <= 18'd0; st <= S_LOW;
            end
            S_LOW: if (t == half) begin
                sck <= 1'b1; sh <= {dat_s[1], sh[7:1]}; t <= 18'd0; st <= S_HIGH; ack_low <= 1'b0;
            end
            S_HIGH: begin
                if (b == 3'd7 && !ack_s[1]) ack_low <= 1'b1;
                if (t == half) begin
                    t <= 18'd0;
                    b <= b + 3'd1;
                    if (b != 3'd7) begin sck <= 1'b0; cmd <= tx[b + 3'd1]; st <= S_LOW; end
                    else begin
                        cmd <= 1'b1;
                        case (n)
                            4'd0: ;
                            4'd1: begin
                                analog <= is_ana;
                                if (is_dig || is_ana) last <= is_ana ? 4'd8 : 4'd4;
                            end
                            4'd2: good <= sh == 8'h5A && last != 4'd2;
                            4'd3: btn[7:0]  <= sh;
                            4'd4: btn[15:8] <= sh;
                            default: axes <= {sh, axes[31:8]};
                        endcase
                        st <= (n == last) ? S_END : S_ACK;
                    end
                end
            end
            S_ACK: begin
                if (!ack_s[1]) ack_low <= 1'b1;
                if ((ack_low && ack_s[1]) || t == 18'(ACKTO)) begin t <= 18'd0; st <= S_GAP; end
            end
            S_GAP: if (t == 18'(GAP)) begin
                n <= n + 4'd1; sck <= 1'b0; cmd <= 1'b0;    // 42h and 00h start with a 0
                t <= 18'd0; st <= S_LOW;
            end
            default: if (t == 18'(SEL)) begin               // S_END
                att1_n <= 1'b1; att2_n <= 1'b1;
                if (good) begin
                    btn_r[port]  <= ~btn;
                    axes_r[port] <= analog ? axes : 32'h80808080;
                    miss[port]   <= 3'd0;
                end else if (miss[port] == 3'(MISS)) begin
                    btn_r[port]  <= 16'd0;
                    axes_r[port] <= 32'h80808080;
                end else miss[port] <= miss[port] + 3'd1;
                port <= ~port; t <= 18'd0; st <= S_IDLE;
            end
        endcase
    end

    // the buttons as they come: [0] select [1] L3 [2] R3 [3] start [4] up [5] right [6] down
    // [7] left [8] L2 [9] R2 [10] L1 [11] R1 [12] triangle [13] circle [14] cross [15] square
    function automatic [15:0] key(input [15:0] k, input [31:0] a, input sd);
        key = {k[3], k[0], k[2], k[1], k[9], k[8], k[11], k[10], k[15], k[12], k[14], k[13],
               k[5] | (sd && a[23:16] > 8'hC0), k[7] | (sd && a[23:16] < 8'h40),
               k[6] | (sd && a[31:24] > 8'hC0), k[4] | (sd && a[31:24] < 8'h40)};
    endfunction
    assign key1 = key(btn_r[0], axes_r[0], stick_dirs);
    assign key2 = key(btn_r[1], axes_r[1], stick_dirs);
    assign joy1 = {axes_r[0][15:8], axes_r[0][7:0], axes_r[0][31:24], axes_r[0][23:16]};
    assign joy2 = {axes_r[1][15:8], axes_r[1][7:0], axes_r[1][31:24], axes_r[1][23:16]};
endmodule
`default_nettype wire
