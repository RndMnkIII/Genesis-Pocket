#!/bin/sh
# pocket_analogizer whole, set through analogizer.bin (tb_shell.sv)
set -eu
cd "$(dirname "$0")/.."
b=${TMPDIR:-/tmp}/anz_shell; mkdir -p "$b"
sed -n '/^\/\/ stands in/,$p' sim/tb_pads.sv > "$b/stubs.sv"
verilator --binary --timing -O3 -j 2 -Wno-fatal -Wno-lint -Wno-style -Wno-MULTIDRIVEN -Wno-BLKANDNBLK -Wno-COMBDLY -Wno-INITIALDLY -Wno-CASEINCOMPLETE -Wno-LATCH -Wno-TIMESCALEMOD -Wno-PINMISSING -Wno-SYNCASYNCNET --top-module tb --Mdir "$b" \
    sim/tb_shell.sv "$b/stubs.sv" ../core/pocket_analogizer.sv $(ls *.v *.sv | grep -v -e scandoubler -e yc_out) > "$b.log" 2>&1 || { grep -m 20 '^%Error' "$b.log"; exit 1; }
stdbuf -oL "$b/Vtb" | grep --line-buffered -v '^- ' | tee "$b.out"; grep -q '^OK' "$b.out"
