// The SNAC module with PlayStation and N64 pads on the cartridge pins, as the adapter wires them.
`timescale 1ns/1ps
module psx_pad (input sck, cmd, att_n, output reg dat = 1'b1, output reg ack_n = 1'b1);
    parameter ACK = 1; reg [7:0] id = 8'h41; reg [15:0] btn = 16'hFFFF; reg [31:0] ax = 32'h80808080; reg there = 1;
    integer bitn = 0, byten = 0; reg [7:0] rx = 0, tx = 8'hFF; integer badcmd = 0;
    function [7:0] resp(input integer n); case (n) 0: resp = 8'hFF; 1: resp = id; 2: resp = 8'h5A; 3: resp = btn[7:0]; 4: resp = btn[15:8]; 5: resp = ax[7:0]; 6: resp = ax[15:8]; 7: resp = ax[23:16]; 8: resp = ax[31:24]; default: resp = 8'hFF; endcase endfunction
    reg ackreq = 0; always @(ackreq) begin #10000 ack_n = 0; #2500 ack_n = 1'b1; end
    always @(negedge att_n) begin bitn = 0; byten = 0; tx = resp(0); end
    always @(posedge att_n) dat = 1'b1;
    always @(negedge sck) if (!att_n && there) begin #200 dat = tx[bitn]; end
    always @(posedge sck) if (!att_n && there) begin
        rx[bitn] = cmd; bitn = bitn + 1;
        if (bitn == 8) begin
            bitn = 0; if (byten == 0 && rx != 8'h01) badcmd++; if (byten == 1 && rx != 8'h42) badcmd++; if (byten > 1 && rx != 0) badcmd++;
            byten = byten + 1; tx = resp(byten);
            if (ACK && byten < 3 + 2 * id[3:0]) ackreq = ~ackreq;
        end
    end
endmodule
module n64_pad (input line, output reg pull = 0);   // pull: this pad holds the line low
    reg [31:0] r = 0; reg there = 1; reg [8:0] sh = 0; integer k, n = 0; time f;
    always @(negedge line) if (!pull) begin if ($time - f > 20000) n = 0; f = $time; end
    always @(posedge line) if (!pull && there) begin sh = {sh[7:0], ($time - f) < 2000}; n = n + 1;
        if (n == 9) begin n = 0; if (sh[8:1] == 8'h01) begin #3000;
            for (k = 31; k >= 0; k--) begin pull = 1; #(r[k] ? 1000 : 3000) pull = 0; #(r[k] ? 3000 : 1000); end
            pull = 1; #2000 pull = 0; end end end
endmodule
module tb;
    localparam integer HZ = `HZ; reg clk = 0; always #(0.5e9/HZ) clk = ~clk;
    reg [4:0] ty = 0; wire [15:0] p1, p2, p3, p4; wire [31:0] j1, j2;
    wire [7:4] b0; wire [7:0] b1, b2, b3; wire p30, p31, p30d, p31d, b0d; integer errors = 0;
    openFPGA_Pocket_Analogizer #(.MASTER_CLK_FREQ(HZ), .LINE_LENGTH(432)) dut (.i_clk(clk), .i_rst(1'b0), .i_ena(1'b1), .video_clk(clk), .analog_video_type(4'd0),
        .R(8'd0), .G(8'd0), .B(8'd0), .Hblank(1'b0), .Vblank(1'b0), .BLANKn(1'b0), .Hsync(1'b0), .Vsync(1'b0), .Csync(1'b1), .CHROMA_PHASE_INC(40'd0), .PALFLAG(1'b0), .ce_pix(1'b0), .scandoubler(1'b1), .fx(3'd0),
        .conf_AB(ty[4:2] == 3'b100), .game_cont_type(ty), .p1_btn_state(p1), .p1_joy_state(j1), .p2_btn_state(p2), .p2_joy_state(j2), .p3_btn_state(p3), .p4_btn_state(p4),
        .i_VIB_SW1(2'd0), .i_VIB_DAT1(8'd0), .i_VIB_SW2(2'd0), .i_VIB_DAT2(8'd0), .busy(),
        .cart_tran_bank2(b2), .cart_tran_bank2_dir(), .cart_tran_bank3(b3), .cart_tran_bank3_dir(), .cart_tran_bank1(b1), .cart_tran_bank1_dir(), .cart_tran_bank0(b0), .cart_tran_bank0_dir(b0d),
        .cart_tran_pin30(p30), .cart_tran_pin30_dir(p30d), .cart_pin30_pwroff_reset(), .cart_tran_pin31(p31), .cart_tran_pin31_dir(p31d), .DBG_TX(), .o_stb());
    reg psx = 1;
    wire d1, d2, a1, a2;
    psx_pad #(.ACK(1)) pad1 (.sck(p30), .cmd(p31), .att_n(b1[6] | ~psx), .dat(d1), .ack_n(a1));
    psx_pad #(.ACK(0)) pad2 (.sck(p30), .cmd(p31), .att_n(b1[7] | ~psx), .dat(d2), .ack_n(a2));
    // each line is high unless the console, through its translator, or the pad pulls it low
    wire [3:0] pl;
    wire [3:0] cl = {b0d & ~b0[7], b0d & ~b0[4], p31d & ~p31, p30d & ~p30};
    wire [3:0] nl = psx ? 4'hF : ~(cl | pl);
    n64_pad n0 (nl[0], pl[0]), n1 (nl[1], pl[1]), n2 (nl[2], pl[2]), n3 (nl[3], pl[3]);
    assign b0[7] = b0d ? 1'bz : psx ? d1 & d2 : nl[3];
    assign b0[6] = b0d ? 1'bz : psx ? a1 & a2 : 1'b1;
    assign b0[5] = b0d ? 1'bz : 1'b1;
    assign b0[4] = b0d ? 1'bz : psx ? 1'b1 : nl[2];
    assign p30 = p30d ? 1'bz : psx ? 1'b1 : nl[0];
    assign p31 = p31d ? 1'bz : psx ? 1'b1 : nl[1];
    integer both = 0; always @(posedge clk) if (!psx && (cl & pl) != 0) both++;
    task chk(input [15:0] got, want, input string w); if (got !== want) begin errors++; $display("%s: %04x, not %04x", w, got, want); end endtask
    task wait_ms(input integer ms); #(ms * 1.0e6); endtask
    initial begin
        ty = 5'h11; pad2.id = 8'h73; wait_ms(12); chk(p1, 0, "rest 1"); chk(p2, 0, "rest 2");
        for (int i = 0; i < 16; i++) begin
            automatic int ord[16] = '{4, 6, 7, 5, 13, 14, 12, 15, 10, 11, 8, 9, 1, 2, 0, 3};
            pad1.btn = ~(16'd1 << ord[i]); pad2.btn = ~(16'd1 << ord[15 - i]); wait_ms(8);
            chk(p1, 16'd1 << i, $sformatf("psx 1 button %0d", i)); chk(p2, 16'd1 << (15 - i), $sformatf("psx 2 button %0d", 15 - i));
        end
        pad1.btn = 16'hFFFF; pad2.btn = 16'hFFFF; pad2.ax = {8'h10, 8'hF0, 8'h22, 8'h33};   // left Y up, left X right
        wait_ms(8); chk(p2, 0, "0x11: the stick is not the D-pad");
        ty = 5'h13; wait_ms(12); chk(p2, 16'h0009, "0x13: up and right"); if (j2 !== 32'h223310F0) begin errors++; $display("joy2 %08x", j2); end
        chk(p1, 0, "digital pad on 0x13"); if (j1 !== 32'h80808080) errors++;
        ty = 5'h12; wait_ms(20); chk(p2, 16'h0009, "0x12, 125 kHz");
        pad1.btn = 16'hBFFF; wait_ms(12); chk(p1, 16'h0020, "cross"); pad1.there = 0; wait_ms(3); chk(p1, 16'h0020, "held through one miss"); wait_ms(40); chk(p1, 0, "taken out");
        pad1.there = 1; pad1.id = 8'h63; wait_ms(20); chk(p1, 0, "a GunCon is no pad");
        if (pad1.badcmd + pad2.badcmd != 0) begin errors++; $display("bad commands %0d %0d", pad1.badcmd, pad2.badcmd); end
        $display("psx done, %0d errors", errors);
        ty = 0; #1000 psx = 0; ty = 5'h15; wait_ms(5);
        n0.r = 32'h80000000; n1.r = 32'h00080000; n2.r = 32'h10000000; n3.r = 32'h00000050; wait_ms(12);
        chk(p1, 16'h0010, "n64 1: A"); chk(p2, 16'h0080, "n64 2: C up"); 
        chk(p3, `NP > 2 ? 16'h8000 : 0, "n64 3: start"); chk(p4, `NP > 3 ? 16'h0001 : 0, "n64 4: stick up");
        n0.r = 32'h2F3F0000; wait_ms(8); chk(p1, 16'h4FCF, "n64 1: the rest");
        if (both != 0) begin errors++; $display("console and pad on a line at once: %0d", both); end
        if (errors == 0) $display("OK"); else $display("FAILED"); $finish;
    end
endmodule
// stands in for yc_out.sv, which Verilator doesn't take
module yc_out (input clk, input [39:0] PHASE_INC, input PAL_EN, hsync, vsync, csync, input [23:0] din, output [23:0] dout, output hsync_o, vsync_o, csync_o);
    assign {dout, hsync_o, vsync_o, csync_o} = {din, hsync, vsync, csync};
endmodule
// nor this one's bit ranges
module scandoubler (input clk_sys, bypass, input [2:0] ce_divider, output pixel_ena, input [1:0] scanlines, input hb_in, vb_in, hs_in, vs_in, input [5:0] r_in, g_in, b_in, output hb_out, vb_out, hs_out, vs_out, output [5:0] r_out, g_out, b_out);
    assign {pixel_ena, hb_out, vb_out, hs_out, vs_out, r_out, g_out, b_out} = '0;
endmodule
