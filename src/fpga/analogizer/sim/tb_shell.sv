// pocket_analogizer whole, set through analogizer.bin: what it sends in each setting, NTSC and PAL
`timescale 1ps/1ps
module synch_3 #(parameter WIDTH = 1) (input [WIDTH-1:0] i, output reg [WIDTH-1:0] o, input clk);
    reg [WIDTH-1:0] a = 0, b = 0; initial o = 0; always @(posedge clk) {o, b, a} <= {b, a, i};
endmodule
module tb;
    reg c = 0, c74 = 0, pal = 0; always #(pal ? 9398 : 9312) c = ~c; always #6734 c74 = ~c74;
    // the VDP's raster: 3420 clocks a line; interlaced, vsync half a line later in every other field of 262 or 263 lines
    reg h40 = 1, v30 = 0, laced = 0, f = 0; integer t = 0, vc = 0, dot = 0; wire integer D = h40 ? 8 : 10, W = h40 ? 320 : 256, H = v30 ? 240 : 224, VT = pal ? 313 : 262;
    reg ce = 0, hs = 0, vs = 0, hb = 1, vb = 1; reg [23:0] rgb = 0; integer x;
    always @(posedge c) begin
        t <= t == 3419 ? 0 : t + 1; if (t == 3419) begin if (vc == (laced && f ? VT : VT - 1)) begin vc <= 0; f <= ~f; end else vc <= vc + 1; end
        ce <= t % D == D - 1; x = t / D;
        if (ce) begin hb <= !(x >= 40 && x < 40 + W); vb <= vc >= H; hs <= x < 20; rgb <= {8'((x - 40) >> 1), 8'(vc), 8'hA5}; end
        if (vc == H + 10 && t == (laced && f ? 1710 : 0)) vs <= 1; if (vc == H + 13 && t == (laced && f ? 1710 : 0)) vs <= 0;
    end
    reg wr = 0; reg [31:0] d = 0; wire [7:0] b2, b3, b1;
    pocket_analogizer dut (.clk_74a(c74), .bridge_wr(wr), .bridge_addr(32'hF7000000), .bridge_wr_data(d), .clk_sys(c), .pal, .h40, .v30, .ce_pix(ce), .hs, .vs, .hblank(hb), .vblank(vb), .r(rgb[23:16]), .g(rgb[15:8]), .b(rgb[7:0]),
        .pocket_off(), .cont1_key(16'd0), .cont2_key(16'd0), .cont3_key(16'd0), .cont4_key(16'd0), .key1(), .key2(), .key3(), .key4(),
        .cart_tran_bank2(b2), .cart_tran_bank3(b3), .cart_tran_bank1(b1), .cart_tran_bank0(), .cart_tran_pin30(), .cart_tran_pin31());
    wire cs_n = &b3[1:0];     // the sync, on whichever pin the format uses (the other is high)
    integer errors = 0, lns, bad; time last; reg deq = 0, chk = 0; reg [5:0] y0, xp; wire [5:0] gx = dut.v_rgb[17:12], gy = dut.v_rgb[11:6];
    always @(posedge c) begin deq <= dut.v_de; if (chk && dut.v_on && dut.v_de) begin
        if (!deq) begin lns++; y0 <= gy; if (gx != 0) bad++; end else if (gy != y0 || (gx != xp && gx != xp + 6'd1)) bad++;
        xp <= gx; end else if (chk && dut.v_on && deq && xp != 6'((W - 1) >> 3)) bad++; end
    task set(input [31:0] w, input p_, h_, v_, l_, input exp, input integer el, input real us);
        real p; begin pal = p_; h40 = h_; v30 = v_; laced = l_; @(posedge c74); d = {w[7:0], w[15:8], w[23:16], w[31:24]}; wr = 1; @(posedge c74); wr = 0;
            repeat (6) @(posedge vb); @(posedge vs); lns = 0; bad = 0; chk = 1;
            if (us > 0) begin repeat (100) @(negedge cs_n); last = $time; repeat (20) @(negedge cs_n); p = ($time - last) / 20.0e6; end else p = 0; repeat (2) @(posedge vs); chk = 0;
            if (dut.v_on !== exp || p < us - 0.1 || p > us + 0.1 || bad != 0 || (exp && (lns < 2 * el - 20 || lns > 2 * el + 20))) begin errors++; $display("^ wrong"); end
            $display("%08x %s %s %0d lines%s: %0d, line %.3f us, %0d picture lines in two fields, %0d bad", w, pal ? "PAL " : "NTSC", h40 ? "H40" : "H32", H, laced ? " interlaced" : "", dut.v_on, p, lns, bad); end
    endtask
    initial begin #1000000;
        set(32'h20, 0, 1, 0, 0, 0, 0, 63.7);
        set(32'h100020, 0, 1, 0, 0, 1, 224, 63.57); set(32'h200020, 0, 1, 0, 0, 1, 448, 31.79); set(32'h100820, 0, 0, 0, 0, 1, 224, 63.57);
        set(32'h100020, 1, 1, 1, 0, 1, 240, 64.38); set(32'h200020, 1, 1, 1, 0, 1, 480, 32.19); set(32'h100020, 1, 0, 0, 0, 1, 224, 64.38); set(32'h200020, 1, 0, 0, 0, 1, 448, 32.19);
        set(32'h100020, 0, 1, 0, 1, 0, 0, 63.7);      // the VDP's own 480i goes out as it is
        set(32'h200020, 0, 1, 0, 1, 1, 448, 31.85);      // its fields are 262 and 263 lines, and the lines follow
        set(32'h100C20, 0, 1, 0, 0, 0, 0, 0);      // Y/C: the bits mean nothing
        if (errors == 0) $display("OK"); else $display("FAILED"); $finish; end
endmodule
