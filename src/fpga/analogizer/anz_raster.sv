// SPDX-License-Identifier: GPL-3.0-or-later
// Analogizer, 480i/480p and 576i/576p: the output's raster, locked to the game's frame.
// After analogizer_timing.sv of the Analogizer framework (RndMnkIII), with PAL's vertical
// interval added.
//
// Every game frame makes one field (interlaced) or one frame (progressive). The length of
// the game's frame is measured in clocks and spread over the output's lines, half lines
// when interlaced, by an accumulator: the output can't drift from the game, and the game's
// own timing is never touched.
//
// Vertical interval when interlaced, in half lines: NTSC 6 equalising, 6 broad, 6
// equalising; PAL 5, 5, 5. Progressive: vs_n lines of serrated sync from line vs_first.
//
// LINES. ticks is 525 or 625. With hl set (the clocks of half a standard line), a game
// slower than the standard gets more lines rather than longer ones, so the line rate
// stays where a TV expects it: the count is what fits in the game's frame, made odd,
// never under ticks, and half of the extra goes above the picture.
`default_nettype none
module anz_raster (
    input  wire        clk,
    input  wire        frame_start,     // one clock, a game frame apart
    input  wire        il,              // interlaced
    input  wire        pal,             // the vertical interval is PAL's
    input  wire [10:0] ticks,
    input  wire [12:0] hl,              // 0: always ticks
    input  wire [12:0] hs_w, eq_w, broad_w,   // low times, in clocks
    input  wire [14:0] de_x, de_w,      // the picture in the line, in clocks
    input  wire [10:0] v_first, v_n,    // the picture in the field or frame, in lines

    output reg         field = 1'b0,
    output reg         line_start = 1'b0,
    output reg  [10:0] al = 11'd0,      // the picture's line, a clock after line_start
    output reg         v_active = 1'b0, //   and whether this is one
    output reg         de = 1'b0,       // two clocks after the line's counters; cs with it
    output reg         cs = 1'b1        // low: sync
);
    reg  [21:0] fcnt = 22'd0, flen = 22'd900000, nco = 22'd0;
    reg  [10:0] tick = 11'd0;
    reg  [11:0] hf = 12'd0;             // half line of the two fields, or line
    reg  [14:0] tcnt = 15'd0, cnt = 15'd0;
    reg  [10:0] vline = 11'd0;

    // the standard half lines (or lines) that fit in a game frame
    reg  [12:0] mt = 13'd0;
    reg  [10:0] mc = 11'd0, meas = 11'd0, nt = 11'd525;
    wire [10:0] n     = (hl != 13'd0) ? nt : ticks;
    wire [10:0] extra = n - ticks;
    wire [10:0] shift = il ? extra >> 2 : extra >> 1;

    wire [22:0] nsum = {1'b0, nco} + {12'd0, n};
    wire        wrap = nsum >= {1'b0, flen};
    wire        step = !frame_start && wrap && tick != n - 11'd1;

    reg  [10:0] top = 11'd0, bot = 11'd0;
    reg  [14:0] de_end = 15'd0;
    always @(posedge clk) begin
        top    <= v_first + shift + ((il && field) ? (n + 11'd1) >> 1 : 11'd0);
        bot    <= top + v_n;
        de_end <= de_x + de_w;
    end

    always @(posedge clk) begin
        line_start <= 1'b0;
        fcnt <= frame_start ? 22'd0 : fcnt + 22'd1;
        if (frame_start) flen <= fcnt + 22'd1;
        nco  <= frame_start ? 22'd0 : wrap ? 22'(nsum - {1'b0, flen}) : nsum[21:0];

        if (frame_start) begin
            meas <= mc | 11'd1; mc <= 11'd0; mt <= 13'd0;
            if (!il || field) nt <= (meas > ticks) ? meas : ticks;
        end else if (mt == hl - 13'd1) begin mt <= 13'd0; mc <= mc + 11'd1; end
        else mt <= mt + 13'd1;

        cnt  <= cnt + 15'd1;
        tcnt <= tcnt + 15'd1;
        if (frame_start) begin
            tick <= 11'd0; tcnt <= 15'd0;
            if (il && !field) begin     // the second field starts half way along a line
                field <= 1'b1; hf <= {1'b0, n};
            end else begin
                field <= 1'b0; hf <= 12'd0; vline <= 11'd0;
                cnt <= 15'd0; line_start <= 1'b1;
            end
        end else if (step) begin
            tick <= tick + 11'd1; tcnt <= 15'd0; hf <= hf + 12'd1;
            if (!il || hf[0]) begin
                cnt <= 15'd0; line_start <= 1'b1;
                vline <= il ? 11'((hf + 12'd1) >> 1) : 11'(hf + 12'd1);
            end
        end
        al       <= vline - top;
        v_active <= vline >= top && vline < bot;
    end

    // NTSC 6, 12, 18 and PAL 5, 10, 15
    wire [4:0]  e1 = pal ? 5'd5 : 5'd6, e2 = pal ? 5'd10 : 5'd12, e3 = pal ? 5'd15 : 5'd18;
    reg  [11:0] hfield = 12'd0;
    reg         half = 1'b0;
    reg  [14:0] cnt1 = 15'd0, tcnt1 = 15'd0;
    wire        vint  = hfield < {7'd0, e3};
    wire        broad = hfield >= {7'd0, e1} && hfield < {7'd0, e2};
    // progressive: sync on lines e1 to e2 - 1, 6 lines from line 6 or 5 from line 5
    always @(posedge clk) begin
        hfield <= (il && field) ? hf - {1'b0, n} : hf;
        half   <= hf[0];
        cnt1   <= cnt;
        tcnt1  <= tcnt;
        de     <= v_active && cnt1 >= de_x && cnt1 < de_end;
        if (il) cs <= vint ? tcnt1 >= {2'd0, broad ? broad_w : eq_w}
                           : half || cnt1 >= {2'd0, hs_w};
        else    cs <= cnt1 >= {2'd0, broad ? broad_w : hs_w};
    end
endmodule
`default_nettype wire
