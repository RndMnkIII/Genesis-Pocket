#!/bin/sh
# PlayStation and N64 pads through the whole Analogizer module (tb_pads.sv): HZ and the N64 ports the core reads
set -eu
cd "$(dirname "$0")/.."
b=${TMPDIR:-/tmp}/anz_pads; mkdir -p "$b"
verilator --binary --timing -O3 -j 2 -Wno-fatal -Wno-lint -Wno-style -Wno-MULTIDRIVEN -Wno-BLKANDNBLK -Wno-COMBDLY -Wno-INITIALDLY -Wno-CASEINCOMPLETE -Wno-LATCH -Wno-TIMESCALEMOD -Wno-PINMISSING -Wno-SYNCASYNCNET --top-module tb --Mdir "$b" \
    +define+HZ=$1 +define+NP=$2 sim/tb_pads.sv openFPGA_Pocket_Analogizer.v openFPGA_Pocket_Analogizer_SNAC.sv vga_out_sw.v \
    clock_divider_fract.v serlatch_gc.v pcengine_gc.v pcengine_game_controller_multitap.v analogizer_n64.sv anz_psx.sv anz_sync.sv > "$b.log" 2>&1 || { grep -m 20 '^%Error' "$b.log"; exit 1; }
stdbuf -oL "$b/Vtb" | grep --line-buffered -v '^- ' | tee "$b.out"; grep -q '^OK' "$b.out"
