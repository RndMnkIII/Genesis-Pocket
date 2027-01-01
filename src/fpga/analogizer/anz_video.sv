// SPDX-License-Identifier: GPL-3.0-or-later
// Analogizer: the game's picture on 480 or 576 lines, for RGBS, RGsB and YPbPr.
//
//   lines 1   480i, or 576i when pal         lines 2   480p or 576p (31 kHz)
//   turn  1   a quarter clockwise, 2 counter-clockwise (ROTATE builds, 320 x 240 games)
//
// These are analogizer.bin's bits 21:20 and 23:22 (Analogizer Toolbox). The raster, the
// ring of lines and the turned frame are in their own files; here are the figures, worked
// out from CLK_HZ: widths from BT.601/SMPTE 170M (525 lines) and BT.470 (625), halved for
// the progressive ones, and the picture in the middle of the active area.
//
// active goes high at the start of a field once what goes out is the game's, and low as
// soon as it isn't: the caller sends the game's own picture meanwhile.
`default_nettype none
module anz_video #(
    parameter integer CLK_HZ  = 27_000_000,
    parameter integer V_TOTAL = 262,    // the game's lines in a frame, NTSC ...
    parameter integer V_TOTAL_PAL = 313,// ... and PAL
    parameter         VAR_LINES = 1'b0, // more lines for a game slower than 59.9 Hz
    parameter integer EXTRA = 0,        //   and how many of them go above the picture
    parameter integer LAG = 1,          // lines between a line's last dot and its showing
    parameter         ROTATE = 1'b0
)(
    input  wire        clk,             // the DAC's clock
    input  wire [1:0]  lines, turn,     // quasi-static, clk
    input  wire        pal,
    input  wire [3:0]  dot,             // clocks a dot of the game, even
    input  wire [8:0]  width,           // its dots in a line
    input  wire [7:0]  height,          // its lines

    input  wire        ce_pix,
    input  wire [17:0] rgb,
    input  wire        hblank, vblank,

    output reg         active = 1'b0,
    output reg  [17:0] out_rgb = 18'd0,
    output reg         out_de = 1'b0,
    output reg         out_cs_n = 1'b1,

    // the turned picture's pages (ROTATE)
    input  wire        clk_g, ce_g,     // the game again, in the pages' clock
    input  wire [15:0] rgb_g,
    input  wire        hblank_g, vblank_g,
    output wire        page, rd_page, wr, rd,
    output wire [16:0] wr_addr, rd_addr,
    output wire [15:0] wr_data,
    input  wire        rd_ack,
    input  wire [15:0] rd_data
);
    function automatic [14:0] ns(input integer t);      // nanoseconds in clocks
        ns = 15'((longint'(CLK_HZ) * longint'(t) + 64'd500_000_000) / 64'd1_000_000_000);
    endfunction

    wire on  = lines == 2'd1 || lines == 2'd2;
    wire il  = lines != 2'd2;
    wire rot = ROTATE && on && (turn == 2'd1 || turn == 2'd2);

    // ---------------------------------------------------------- the figures
    reg  [10:0] ticks = 11'd525, v_first = 11'd0, v_n = 11'd0;
    reg  [12:0] hs_w = 13'd0, eq_w = 13'd0, broad_w = 13'd0;
    reg  [14:0] de_x = 15'd0, de_w = 15'd0, centre = 15'd0, pic = 15'd0;
    reg  [5:0]  delay = 6'd0;
    wire [7:0]  h    = rot ? 8'd240 : height;
    wire [10:0] above = {3'd0, 8'd240 - h};              // twice the lines NTSC leaves over the picture
    always @(posedge clk) begin
        ticks   <= pal ? 11'd625 : 11'd525;
        hs_w    <= 13'(il ? ns(4700) : ns(2350));
        eq_w    <= 13'(ns(2300));
        broad_w <= 13'(il ? (pal ? ns(27300) : ns(27080)) : (pal ? ns(29650) : ns(29430)));
        centre  <= il ? (pal ? ns(36400) : ns(35730)) : (pal ? ns(18200) : ns(17865));
        pic     <= rot ? (il ? ns(29620) : ns(14810)) : 15'(width * dot) >> !il;
        de_x    <= centre - (pic >> 1);
        de_w    <= pic;
        v_n     <= il ? {3'd0, h} : {2'd0, h, 1'b0};
        // the first line under the vertical interval, and the picture in the middle of
        // 240 (480) or 288 (576) lines
        v_first <= il ? (pal ? 11'd49 : 11'd21) + (above >> 1) : (pal ? 11'd97 : 11'd42) + above;
        // the lines from the game's picture's end to the output's frame, which puts the
        // output LAG lines behind the game
        delay   <= 6'((pal ? V_TOTAL_PAL + 1 - 49 : V_TOTAL + 1 - 21 - EXTRA) + LAG
                      - 32'(h) - 32'(above >> 1));
    end
    // dots a clock: 240 in the turned picture's width
    wire [15:0] step_x = il ? 16'((240 * 65536) / 32'(ns(29620))) : 16'((240 * 65536) / 32'(ns(14810)));

    // ------------------------------------------------------------ the parts
    wire        frame_start, ring_ready, field, line_start, v_active, de, cs;
    wire [10:0] al;
    wire [17:0] ring_rgb;

    anz_raster u_raster (
        .clk (clk), .frame_start (frame_start), .il (il), .pal (pal), .ticks (ticks),
        .hl (VAR_LINES ? 13'(ns(31778)) : 13'd0),
        .hs_w (hs_w), .eq_w (eq_w), .broad_w (broad_w), .de_x (de_x), .de_w (de_w),
        .v_first (v_first), .v_n (v_n),
        .field (field), .line_start (line_start), .al (al), .v_active (v_active),
        .de (de), .cs (cs)
    );
    anz_scan480 u_scan (
        .clk (clk), .ce_pix (ce_pix), .rgb (rgb), .hblank (hblank), .vblank (vblank),
        .sync_delay (delay), .frame_start (frame_start), .ready (ring_ready),
        .progressive (!il), .dot (dot), .al (al[2:0]), .de (de), .out_rgb (ring_rgb)
    );

    wire        rot_active;
    wire [15:0] rot_rgb;
    generate if (ROTATE) begin : g_rot
        wire [2:0] cfg_g;
        anz_sync #(.W (3)) s_cfg (.clk (clk_g), .d ({rot ? turn : 2'd0, il}), .q (cfg_g));
        anz_rotate u_rot (
            .clk (clk_g), .enable (cfg_g[2:1] != 2'd0), .turn (cfg_g[2:1]), .il (cfg_g[0]),
            .ce_pix (ce_g), .rgb (rgb_g), .hblank (hblank_g), .vblank (vblank_g),
            .page (page), .rd_page (rd_page), .wr (wr), .wr_addr (wr_addr), .wr_data (wr_data),
            .rd (rd), .rd_addr (rd_addr), .rd_ack (rd_ack), .rd_data (rd_data),
            .clk_v (clk), .frame_start (frame_start), .field (field), .line_start (line_start),
            .al (al), .v_active (v_active), .de (de), .step_x (step_x),
            .active (rot_active), .out_rgb (rot_rgb)
        );
    end else begin : g_norot
        assign {page, rd_page, wr, rd, wr_addr, rd_addr, wr_data} = '0;
        assign rot_active = 1'b0;
        assign rot_rgb = 16'd0;
    end endgenerate

    // ------------------------------------------------------------ the output
    // a change of settings drops it at once; it comes back with a field
    reg  [4:0]  was = 5'd0;
    reg  [1:0]  settle = 2'd0;
    reg         de1 = 1'b0, de2 = 1'b0, cs1 = 1'b1, cs2 = 1'b1;
    always @(posedge clk) begin
        was <= {on, il, rot, pal, 1'b0};
        if (was != {on, il, rot, pal, 1'b0} || !on) begin settle <= 2'd0; active <= 1'b0; end
        else if (frame_start) begin
            if (settle != 2'd3) settle <= settle + 2'd1;
            active <= settle >= 2'd2 && ring_ready && (!rot || rot_active);
        end
        {de2, de1} <= {de1, de};
        {cs2, cs1} <= {cs1, cs};
        out_rgb  <= !de2 ? 18'd0 : rot ? {rot_rgb[15:11], rot_rgb[15], rot_rgb[10:5], rot_rgb[4:0], rot_rgb[4]}
                                       : ring_rgb;
        out_de   <= de2;
        out_cs_n <= cs2;
    end
endmodule
`default_nettype wire
