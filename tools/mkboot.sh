#!/bin/bash
# Build a flashable Android boot image from the CI artifact "tulip-payload".
#
#   NAME=tulip-wide bash tools/mkboot.sh ~/Downloads/tulip-payload.zip [gui]
#
#   NAME   payload inside the zip (default tulip-wide-w750 = iPhone 8, 750x1334):
#            tulip           1125x2436 @3x, 1.44 GiB RAM
#            tulip-wide      the same, wide RAM layout (2.46 GiB)  <- recommended
#            *-s2            750x1624 @2x (faster, shows the red rdar status bar)
#            *-xr            828x1792 @2x (iPhone XR size)
#            tulip-wide-w750 / tulip-wide-se   other panel sizes, see tools/mkadt_tulip.py
#   EXTRA  extra boot-args appended to the command line,
#          e.g. EXTRA="sweetbattery=0 fb_threads=4 tulipusbd=2"
#   FILL=1 stretch the image to the panel width (no side bars)
#   gui    mute the text console (sweetfb_noconsole=1)
#
# The command line is written into the payload (offset 0x48, max 0x260 bytes),
# then shim-tulip/build.py wraps it into a boot image on top of the stock
# boot.img. Flash with:  fastboot flash boot <image>   (then fastboot reboot)
set -e
ZIP="$1"; MODE="$2"; NAME=${NAME:-tulip-wide-w750}
REPO=${REPO:-$HOME/ios-tulip}; STOCK=${STOCK:-$HOME/boot.img}
W=$(mktemp -d "${TMPDIR:-$HOME/work/tmp}/mkb.XXXXXX"); unzip -q "$ZIP" -d "$W"
# A NAME leaked from the Windows environment (COMPUTERNAME) must not pick the payload.
if [ ! -f "$W/$NAME.payload" ]; then
	echo "name '$NAME' is not a payload in this zip; using tulip-wide-w750 (iPhone 8)"
	NAME=tulip-wide-w750
fi
[ -f "$W/$NAME.payload" ] || { echo "no $NAME.payload in the zip"; ls "$W"/*.payload; exit 1; }
CMD="serial=3 keepsyms=1 -noprogress wdt=-1 sweettouch=0 sweetkeys=1 emmcroot=userdata rd=emmcroot0 sdcclk=1 noreset=1 ignition_level=1 unentitled_ios_sim_launch=1 launchd_unsecure_cache=1 cs_enforcement_disable=1 sweetsample=- sweetnull=- sweetiolog=- cpus=4 tulipcpu=1 touchprobe=3 sweetfb_hz=60 tulipadma=1 hidq_size=16384 tulipfb_top=0 tulipfb_shadow=1 fb_threads=6 touchi2c=1 touchfingers=2 touchprio=60 touchpoll=1000 tulipfb_fast=1"
case "$NAME" in *xr*) CMD="$CMD tulipfb_scale=2 tulipfb_xr=1";; *s2*) CMD="$CMD tulipfb_scale=2";; esac
# iPhone 8 mode needs the logical size on the command line: the ADT canvas alone does
# not move IOMobileFramebuffer off its 1125x2436 default, and the image then shrinks
# into a corner instead of filling the panel.
case "$NAME" in
	*tulip-wide-w750*|*wide-w750*) CMD="$CMD tulipfb_w=750 tulipfb_h=1334" ;;
esac
CMD="$CMD sweetbattery=0 sweetvolhome=1 vincefb_fill=1"
[ -n "$EXTRA" ] && CMD="$CMD $EXTRA"
[ -n "$FILL" ] && CMD="$CMD vincefb_fill=1"
[ "$MODE" = "gui" ] && CMD="$CMD sweetfb_noconsole=1"
python3 -I - "$W/$NAME.payload" "$CMD" <<'PY'
import sys
p, c = sys.argv[1], sys.argv[2].encode()
d = bytearray(open(p, 'rb').read())
assert len(c) < 0x260, "command line too long"
d[0x48:0x2a8] = c + b"\0" * (0x260 - len(c))
open(p, 'wb').write(d)
PY
cd "$REPO/shim-tulip"
# wide RAM: the kernel and ramdisk addresses the loader must use
case "$NAME" in *wide*) export TULIP_KA=${KA:-0x48000000} TULIP_RA=${RA:-0x4a000000};; esac
python3 -I build.py "$STOCK" tools "$W/$NAME.payload" > /dev/null
OUT=$HOME/$NAME-$(date +%H%M).img
cp out/tulip-boot.img "$OUT"

# Also put it where Windows can reach it, always under the same name, and print the
# command that works from cmd/PowerShell (the WSL path does not exist there).
WIN=${WIN:-/mnt/c/Users/$USER}
if [ -d "$WIN" ] && cp -f "$OUT" "$WIN/tulip.img" 2>/dev/null; then
	WCMD=$(wslpath -w "$WIN/tulip.img" 2>/dev/null || echo "C:\\Users\\$USER\\tulip.img")
	echo "READY: $OUT"
	echo "WIN:   $WCMD"
	echo "Flash: C:\\platform-tools\\fastboot.exe flash boot $WCMD"
	echo "       C:\\platform-tools\\fastboot.exe reboot"
else
	echo "READY: $OUT"
	echo "Flash: fastboot flash boot $OUT && fastboot reboot"
fi
