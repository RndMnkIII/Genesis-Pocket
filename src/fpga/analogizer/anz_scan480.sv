// SPDX-License-Identifier: GPL-3.0-or-later
// Analogizer: the game's 240p or 288p picture as 480i/480p or 576i/576p, with no frame
// buffer and no frame of delay. After analogizer_480.sv of World Rally's core (RndMnkIII).
//
// The output (anz_raster) is locked to the game's frame, so its lines and the game's run
// at nearly the same rate, and a ring of four lines takes up the difference. Interlaced,
// every line of the game is shown once in each field; progressive, twice. Six bits a
// colour, which is all the adapter's DAC takes.
//
// The ring is read SYNC_DELAY lines behind the game: anz_raster's frame starts that many
// lines after the picture ends.
`default_nettype none
module anz_scan480 (
    input  wire        clk,
    input  wire        ce_pix,          // one clock a dot; the rest holds between them
    input  wire [17:0] rgb,
    input  wire        hblank, vblank,
    input  wire [5:0]  sync_delay,      // game lines from the picture's end to frame_start
    output reg         frame_start = 1'b0,
    output reg         ready = 1'b0,    // two whole frames have been seen

    input  wire        progressive,
    input  wire [3:0]  dot,             // clocks a dot when interlaced, even; half in progressive
    input  wire [2:0]  al,                // from anz_raster
    input  wire        de,
    output reg  [17:0] out_rgb = 18'd0  // two clocks after de
);
    // ------------------------------------------------------------- the game
    reg                hb_q = 1'b1, vb_q = 1'b1, had = 1'b0;
    reg  [8:0]         wx = 9'd0;
    reg  [1:0]         wl = 2'd0;
    reg  [5:0]         n = 6'h3F;       // lines since the picture's end
    reg  [1:0]         frames = 2'd0;
    wire [1:0]         rl;
    wire [8:0]         wx_now = hb_q ? 9'd0 : wx;

    // 4 x 320, three M10Ks: a line starts at 320 times its number
    (* ramstyle = "M10K, no_rw_check" *) reg [17:0] ring [0:1279];
    reg  [10:0]        wbase = 11'd0, rbase = 11'd0;
    always @(posedge clk) begin
        wbase <= {1'b0, wl, 8'd0} + {3'd0, wl, 6'd0};
        rbase <= {1'b0, rl, 8'd0} + {3'd0, rl, 6'd0};
    end

    always @(posedge clk) begin
        frame_start <= 1'b0;
        if (ce_pix) begin
            hb_q <= hblank;
            vb_q <= vblank;
            if (hblank && !hb_q) begin
                if (had) wl <= wl + 2'd1;
                had <= 1'b0;
            end
            if (vblank) wl <= 2'd0;
            if (vblank && !vb_q) n <= 6'd0;
            else if (hb_q && !hblank && n != 6'h3F) begin
                n <= n + 6'd1;
                if (n == sync_delay - 6'd1) begin
                    frame_start <= 1'b1;
                    if (frames != 2'd2) frames <= frames + 2'd1;
                    ready <= frames != 2'd0;
                end
            end
            if (!hblank && !vblank) begin
                had <= 1'b1;
                wx  <= wx_now + 9'd1;
                ring[wbase + {2'd0, wx_now}] <= rgb;
            end
        end
    end

    // ----------------------------------------------------------- the output
    assign rl = progressive ? al[2:1] : al[1:0];
    wire [3:0]  last = (progressive ? {1'b0, dot[3:1]} : dot) - 4'd1;
    reg  [3:0]  sub = 4'd0;
    reg  [8:0]  col = 9'd0;
    reg  [17:0] q = 18'd0;
    reg         de1 = 1'b0;
    always @(posedge clk) begin
        if (!de)              begin sub <= 4'd0; col <= 9'd0; end
        else if (sub == last) begin sub <= 4'd0; col <= col + 9'd1; end
        else                  sub <= sub + 4'd1;
        q       <= ring[rbase + {2'd0, col}];
        de1     <= de;
        out_rgb <= de1 ? q : 18'd0;
    end
endmodule
`default_nettype wire
