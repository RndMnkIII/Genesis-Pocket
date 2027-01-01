#!/bin/sh
# 480i/480p, 576i/576p and the turned picture (tb_video.sv), for the rasters of the three cores
set -eu
cd "$(dirname "$0")/.."
b=${TMPDIR:-/tmp}/anz_video; mkdir -p "$b"
go() { # name, defines
    n=$1; shift
    verilator --binary --timing -O3 -j 2 -Wno-fatal -Wno-WIDTH -Wno-lint -Wno-style --top-module tb --Mdir "$b/$n" "$@" \
        anz_*.sv sim/tb_video.sv ${EXTRA_SRC:-} > "$b.log" 2>&1 || { grep -m 20 '^%Error' "$b.log"; exit 1; }
    echo "== $n"; "$b/$n/Vtb" | tee "$b.out" | grep --line-buffered -v '^- '; grep -q '^OK' "$b.out"
}
d() { echo "+define+HZ=$1 +define+DOT=$2 +define+HT=$3 +define+VT=$4 +define+W=$5 +define+H=$6 +define+PAL=$7 +define+VAR=$8 +define+EXTRA=$9"; }
sel=${1:-all}
case $sel in all|toaplan) EXTRA_SRC=sim/psram_model.sv go toaplan $(d 27000000 4 432 262 320 240 0 0 0) +define+LAG=1 +define+ROT=1 +define+GCLK=94500000 +define+PAGES=pages_psram +define+RLAT=12 ;; esac
case $sel in all|cave) EXTRA_SRC=sim/sram_model.sv go cave $(d 28000000 4 448 272 320 240 0 1 5) +define+LAG=2 +define+ROT=1 +define+GCLK=96000000 +define+PAGES=pages_sram +define+RLAT=12 ;; esac
case $sel in all|genesis)
    go gen_ntsc_h40 $(d 53693175 8 427 262 320 224 0 0 0) +define+LAG=1 +define+ROT=0 +define+RLAT=4
    go gen_ntsc_h32 $(d 53693175 10 342 262 256 224 0 0 0) +define+LAG=1 +define+ROT=0 +define+RLAT=4
    go gen_pal_h40 $(d 53203424 8 427 313 320 240 1 0 0) +define+LAG=1 +define+ROT=0 +define+RLAT=4
    go gen_pal_h32 $(d 53203424 10 342 313 256 224 1 0 0) +define+LAG=1 +define+ROT=0 +define+RLAT=4 ;;
esac
