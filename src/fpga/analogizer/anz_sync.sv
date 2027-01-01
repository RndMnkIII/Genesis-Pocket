// SPDX-License-Identifier: GPL-3.0-or-later
// Two flip-flops into clk. For quasi-static words, single bits and Gray codes.
`default_nettype none
module anz_sync #(parameter integer W = 1) (
    input  wire         clk,
    input  wire [W-1:0] d,
    output reg  [W-1:0] q = '0
);
    (* altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS" *)
    reg [W-1:0] m = '0;
    always @(posedge clk) {q, m} <= {m, d};
endmodule
`default_nettype wire
