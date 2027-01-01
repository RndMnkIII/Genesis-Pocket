// Every dot of 480i, 480p, 576i, 576p and the turned ones against the game's, and the
// sync's line, field and pulse figures. A synthetic game, its clock the DAC's (or, with
// PAGES, the pages' clock GMUL times the DAC's over GDIV).
`timescale 1ns/1ps
module tb;
    localparam integer CLK_HZ = `HZ, DOT = `DOT, HT = `HT, VT = `VT, H = `H, W = `W;
    localparam real    T = 1.0e9 / CLK_HZ;
    reg clk = 0; always #(T/2) clk = ~clk;
    reg clk_g = 0;
`ifdef GCLK
    always #(0.5e9/`GCLK) clk_g = ~clk_g;
`else
    always @* clk_g = clk;
`endif
    integer errors = 0;
    function automatic [17:0] pat(input integer x, y, f);
        pat = 18'(x * 131 + y * 2053 + ((x ^ y) << 9) + f * 7919);
    endfunction
    // ------------------------------------------------------------- the game
    integer sub = 0, hc = 0, vc = 0, f = 0;
    reg ce = 0, hb = 1, vb = 1; reg [17:0] rgb = 0;
    always @(posedge clk) begin
        ce <= 0; sub <= sub + 1;
        if (sub == DOT - 1) begin
            sub <= 0; ce <= 1;
            hb <= hc >= W; vb <= vc >= H; rgb <= pat(hc, vc, f);
            hc <= hc + 1;
            if (hc == HT - 1) begin hc <= 0; vc <= vc + 1; if (vc == VT - 1) begin vc <= 0; f <= f + 1; end end
        end
    end
    // the same in the pages' clock: taken whole on a toggle
    reg tg = 0; reg [20:0] held = 0;
    always @(posedge clk) if (ce) begin tg <= ~tg; held <= {hb, vb, 1'b0, rgb}; end
    reg [2:0] tgs = 0; reg ce_g = 0;
    always @(posedge clk_g) begin tgs <= {tgs[1:0], tg}; ce_g <= tgs[2] ^ tgs[1]; end

    reg [1:0] lines = 0, turn = 0;
    wire active, de, csn; wire [17:0] o;
    wire page, rd_page, wr, rd; wire [16:0] wa, ra; wire [15:0] wd; wire rack; wire [15:0] rdt;
    anz_video #(.CLK_HZ(CLK_HZ), .V_TOTAL(`PAL ? 262 : VT), .V_TOTAL_PAL(VT), .VAR_LINES(`VAR), .EXTRA(`EXTRA), .LAG(`LAG), .ROTATE(`ROT)) dut (
        .clk(clk), .lines(lines), .turn(turn), .pal(`PAL), .dot(4'(DOT)), .width(9'(W)), .height(8'(H)),
        .ce_pix(ce), .rgb(rgb), .hblank(hb), .vblank(vb),
        .active(active), .out_rgb(o), .out_de(de), .out_cs_n(csn),
        .clk_g(clk_g), .ce_g(ce_g), .rgb_g({held[17:13], held[11:6], held[5:1]}), .hblank_g(held[20]), .vblank_g(held[19]),
        .page(page), .rd_page(rd_page), .wr(wr), .rd(rd), .wr_addr(wa), .rd_addr(ra), .wr_data(wd), .rd_ack(rack), .rd_data(rdt));
`ifdef PAGES
    `PAGES u_pages (.clk(clk_g), .page(page), .rd_page(rd_page), .wr(wr), .rd(rd), .wr_addr(wa), .rd_addr(ra), .wr_data(wd), .rd_ack(rack), .rd_data(rdt));
`else
    assign rack = 0; assign rdt = 0;
`endif
    // ---------------------------------------------------- the picture's dots
    // the output's line and the place in it, from sync alone
    integer ln, dots, bad, seen, fields; real t0, tl;
    reg de_q = 0, csn_q = 1; integer cx = 0, line = -1, fld = 0, dw = 0;
    wire prog = lines == 2; wire t90 = turn != 0;
    integer shown = -1;                       // the game's frame on show
    function automatic [17:0] trunc(input [17:0] p);  // as RGB565 keeps it
        trunc = {p[17:13], p[17], p[11:6], p[5:1], p[5]};
    endfunction
    reg fieldq; integer L, R, sx, sy, xx; reg [17:0] want; integer width_px;
    reg busy = 0; integer vgap = 0;
    always @(posedge clk) begin
        de_q <= de; 
        if (active && busy) begin
            if (de && !de_q) begin cx = 0; if (vgap > 20 * (W * DOT)) begin line = 0; fields = fields + 1; end else line = line + 1; end
            if (!de) vgap = vgap + 1; else vgap = 0;
            if (de && line >= 0) begin
                fieldq = dut.field;
                if (!t90) begin
                    sx = cx / (prog ? DOT / 2 : DOT); sy = prog ? line / 2 : line;
                end else begin
                    xx = int'($floor(real'(cx) * real'(dut.step_x) / 65536.0));
                    L = prog ? line : 2 * line + fieldq; R = (2 * L) / 3;
                    if (turn == 1) begin sx = R; sy = 239 - xx; end else begin sx = 319 - R; sy = xx; end
                end
                if (cx == 0 && line == 0) begin   // which frame: the one it agrees with
                    shown = -1;
                    for (int k = 0; k < 3; k++) begin
                        want = pat(sx, sy, f - k); if (t90) want = trunc(want);
                        if (shown < 0 && want == o) shown = f - k;
                    end
                    if (!t90 && shown != f) begin errors++; $display("not this frame %0d %0d", shown, f); end
                    if (t90 && shown != f - 1) begin errors++; $display("turned: frame %0d at %0d", shown, f); end
                end
                want = pat(sx, sy, shown); if (t90) want = trunc(want);
                if (want !== o) begin bad = bad + 1; if (bad < 6) $display("  line %0d cx %0d: %05x, not %05x (dot %0d,%0d)", line, cx, o, want, sx, sy); end
                dots = dots + 1;
                cx = cx + 1;
            end
            if (de && line >= (prog ? 2 * (t90 ? 240 : H) : (t90 ? 240 : H))) begin bad = bad + 1; end
        end
    end
    // ------------------------------------------------------------- the sync
    integer nlow[3]; integer low = 0, period = 0, lines_seen = 0, hsn = 0; real pmin = 1e9, pmax = 0;
    integer w1, w2, w3, lowsum = 0; integer hs_short = 0, hs_eq = 0, hs_broad = 0; integer lastfall = 0, now = 0;
    integer fieldlen = 0, flen_min = 1 << 30, flen_max = 0; reg bq = 0; integer bstart = 0;
    always @(posedge clk) begin
        now = now + 1; csn_q <= csn;
        if (active && busy) begin
            if (!csn) low = low + 1;
            if (csn && !csn_q) begin
                if (low * T > 20000.0) begin if (!bq) begin
                        if (bstart > 0) begin fieldlen = now - bstart; if (fieldlen < flen_min) flen_min = fieldlen; if (fieldlen > flen_max) flen_max = fieldlen; end
                        bstart = now; end bq = 1; hs_broad = hs_broad + 1; end
                else begin bq = 0; if (!prog && low * T < 3000.0) hs_eq = hs_eq + 1; else begin hs_short = hs_short + 1; w1 = low; end end
                low = 0;
            end
            if (!csn && csn_q) begin
                if (lastfall > 0) begin real p; p = (now - lastfall) * T / 1000.0;
                    if (p > (prog ? 20.0 : 50.0)) begin if (p < pmin) pmin = p; if (p > pmax) pmax = p; end end
                lastfall = now; end
        end
    end
    task run(input [1:0] l, t);
        begin
            lines = l; turn = t; busy = 0;
            repeat (8 * VT * HT * DOT) @(posedge clk);
            if (!active) begin $display("never active"); errors++; end
            @(negedge dut.v_active); vgap = 1 << 20;
            dots = 0; bad = 0; fields = 0; line = -1; pmin = 1e9; pmax = 0; hs_short = 0; hs_eq = 0; hs_broad = 0; flen_min = 1 << 30; flen_max = 0; bstart = 0; lastfall = 0; low = 0; bq = 0;
            busy = 1;
            repeat (4 * VT * HT * DOT) @(posedge clk);
            busy = 0;
            $display("%0s%0s turn %0d: %0d dots, %0d bad; line %.3f-%.3f us (%.3f kHz), fields %0d; a field: %.1f hs %.1f eq %.1f broad, hs %.2f us; field %0d-%0d clk (%.2f Hz)",
                `PAL ? "576" : "480", l == 1 ? "i" : "p", t, dots, bad, pmin, pmax, 1000.0 / ((pmin + pmax) / 2), fields, hs_short / 4.0, hs_eq / 4.0, hs_broad / 4.0, w1 * T / 1000.0, flen_min, flen_max, CLK_HZ / real'(flen_max));
            if (bad != 0 || dots == 0 || fields != 4) errors++;
            if (pmax - pmin > 2.2 * T / 1000.0) begin errors++; $display("  line length jumps"); end
        end
    endtask
    initial begin
        for (int l = 1; l <= 2; l++) for (int t = 0; t <= (`ROT ? 2 : 0); t++) run(2'(l), 2'(t));
        lines = 0; repeat (1000) @(posedge clk);
        if (active) begin errors++; $display("still active"); end
        if (errors == 0) $display("OK"); else $display("FAILED (%0d)", errors);
        $finish;
    end
endmodule

// two ideal pages, LAT clocks an access
module pages_ideal (input clk, page, rd_page, wr, rd, input [16:0] wr_addr, rd_addr, input [15:0] wr_data, output reg rd_ack = 0, output reg [15:0] rd_data = 0);
    reg [15:0] m [0:262143]; integer c = 0;
    always @(posedge clk) begin
        rd_ack <= 0;
        if (wr) m[{page, wr_addr}] <= wr_data;
        if (rd) c <= 1; else if (c != 0) begin c <= c + 1; if (c == `RLAT - 1) begin c <= 0; rd_ack <= 1; rd_data <= m[{rd_page, rd_addr}]; end end
    end
endmodule
