#!/bin/bash
# Floating windows by touch: hold and drag or pinch on the card, the top strip and the corner with float_handles.
# Headless, one neutral client, through the touch hook.
set -u
SRC=$(cd "$(dirname "$0")/.." && pwd)
W=$(mktemp -d "${TMPDIR:-/tmp}/pg-float.XXXXXX")
. "$SRC/tests/sandbox.sh"
BUILD=$W/build; mkdir -p "$BUILD"
cp -a "$SRC"/* "$BUILD"/ 2>/dev/null; rm -f "$BUILD"/phonegluewc.o
python3 "$SRC/tests/touch-hook.py" "$BUILD/phonegluewc.c"
make -C "$BUILD" phonegluewc phonegluewc-msg ${SAN:+CC="cc -fsanitize=address,undefined -fno-sanitize-recover=undefined -fno-omit-frame-pointer -g"} >/dev/null 2>&1 || { echo "build failed"; exit 1; }
XS=/usr/share/wayland-protocols/stable/xdg-shell/xdg-shell.xml
wayland-scanner client-header $XS "$BUILD/touchlog-xdg-protocol.h"
wayland-scanner private-code $XS "$BUILD/touchlog-xdg-protocol.c"
cc -w -I"$BUILD" -o "$W/touchlog" "$SRC/tests/touchlog.c" "$BUILD/touchlog-xdg-protocol.c" -lwayland-client || exit 1
mkdir -p "$W/cfg/phonegluewc"
conf() { printf 'remember_layout = false\nfloat_handles = %s\noutput = * mode=1080x2400 scale=2.75\n' "$1" >"$W/cfg/phonegluewc/config.conf"; }
printf 'TOUCHLOG_CLOSES=1 TOUCHLOG_TITLE=$1 exec "%s/touchlog" >"%s/log-$1" 2>&1\n' "$W" "$W" >"$W/tl.sh"
COMP=$BUILD/phonegluewc
SANDBOX_PATH="$BUILD"
: >"$W/all.log"
fails=0
session() {
	local n=$1; shift
	comp_start QT_QUICK_BACKEND=software PHONEGLUEWC_SHELL="$SRC/shell" PHONEGLUEWC_KEYBOARD= PHONEGLUEWC_FAKETOUCH="$W/$n.script" "$@"
	comp_wait 1500
	cat "$W/gw.log" >>"$W/all.log"; cp "$W/log-a" "$W/log-$n" 2>/dev/null
	grep -q 'AddressSanitizer\|runtime error' "$W/gw.log" && { grep -m3 'AddressSanitizer\|runtime error' "$W/gw.log"; fails=$((fails + 1)); }
	comp_stop
}
ok() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi; }
float() { echo "x sh $W/tl.sh a"; echo "w 1500"; echo v; echo "w 600"; }
swipe() { local y=0.995 i; echo "d 0 0.5 $y"; echo f; for ((i = 0; i < 8; i++)); do y=$(python3 -c "print(round($y-0.05,4))"); echo "m 0 0.5 $y"; echo f; done; }
open() { swipe; echo "w 250"; echo "u 0"; echo f; echo "w 700"; }
# glide ID FROMX FROMY TOX TOY
glide() { python3 -c "
for i in range(1,7): print(f'm $1 {$2+($4-$2)*i/6:.4f} {$3+($5-$3)*i/6:.4f}'); print('f')"; }
g() { grep "^GEOM $1 client title=a " "$W/all.log" | head -1 | sed 's/.* geom=\([-0-9,]*\) .*/\1/'; }
cmp() { python3 -c "
a=list(map(int,'$1'.split(',')));b=list(map(int,'$2'.split(',')))
import sys; sys.exit(0 if $3 else 1)"; }

conf false
# the window sits in the middle of the screen, so in the middle of its card
{ echo "w 2500"; float; echo "g f0"; open; echo "g o0"
  echo "d 0 0.5 0.43"; echo f; echo "w 400"; glide 0 0.5 0.43 0.6 0.5; echo "w 150"; echo "g f1"; echo "u 0"; echo f; echo "w 400"; echo "g f2"
  echo "d 0 0.4 0.47"; echo f; echo "w 400"; echo "d 1 0.6 0.47"; echo f; glide 1 0.6 0.47 0.68 0.47; echo "w 150"; echo "g p1"
  echo "u 1"; echo f; glide 0 0.4 0.47 0.35 0.47; echo "w 150"; echo "g p2"; echo "u 0"; echo f; echo "w 400"
  echo "w 1000"; echo "d 0 0.5 0.47"; echo f; for y in 0.45 0.42 0.38 0.33 0.27 0.2; do echo "w 16"; echo "m 0 0.5 $y"; echo f; done; echo "u 0"; echo f; echo "w 1500"; echo "g q1"
  echo "x true"; echo "w 300"; } >"$W/ov.script"
session ov
f0=$(g f0) f1=$(g f1) f2=$(g f2) p1=$(g p1) p2=$(g p2)
echo "  float $f0 moved $f1 dropped $f2 pinched $p1 then $p2"
ok "the window floats in the middle"          '[ -n "$f0" ] && cmp "$f0" "$f0" "a[0]>20 and a[2]<330"'
ok "held and dragged, it moves right and down" 'cmp "$f0" "$f1" "b[0]-a[0]>25 and b[1]-a[1]>40 and b[2:]==a[2:]"'
ok "it stays where it was dropped"            '[ "$f2" = "$f1" ]'
ok "a second finger pinches it wider"         'cmp "$f2" "$p1" "b[2]-a[2]>30 and b[3]-a[3]>30"'
ok "lifting it, the first finger moves it again, same size" 'cmp "$p1" "$p2" "b[0]<a[0] and b[2:]==a[2:]"'
ok "a quick drag without the hold leaves it where it is" '[ "$(g q1)" = "$p2" ]'

conf true
# 3/5 of the area: about 236x502 at 78,221; the strip is its top 36, the corner its last 48
{ echo "w 2500"; float; echo "g h0"
  echo "d 0 0.5 0.26"; echo f; glide 0 0.5 0.26 0.4 0.2; echo "w 150"; echo "u 0"; echo f; echo "w 400"; echo "g h1"
  echo v; echo "w 300"; echo v; echo "w 600"; echo "g h2"
  echo "d 0 0.77 0.79"; echo f; glide 0 0.77 0.79 0.87 0.86; echo "w 150"; echo "u 0"; echo f; echo "w 400"; echo "g h3"
  echo "d 0 0.5 0.5"; echo f; glide 0 0.5 0.5 0.3 0.4; echo "u 0"; echo f; echo "w 400"; echo "g h4"
  echo "x true"; echo "w 300"; } >"$W/bar.script"
session bar
h0=$(g h0) h1=$(g h1) h2=$(g h2) h3=$(g h3) h4=$(g h4)
echo "  float $h0 bar $h1 again $h2 corner $h3 body $h4"
ok "the top strip moves it with the finger"   'cmp "$h0" "$h1" "a[0]-b[0]>30 and a[1]-b[1]>40 and b[2:]==a[2:]"'
ok "the corner resizes it from under the finger" 'cmp "$h2" "$h3" "b[2]-a[2]>30 and b[3]-a[3]>40 and b[:2]==a[:2]"'
ok "a drag on the body goes to the app"       '[ "$h4" = "$h3" ] && grep -q "^touch motion" "$W/log-bar"'

conf false
{ echo "w 2500"; float; echo "g n0"
  echo "d 0 0.5 0.26"; echo f; glide 0 0.5 0.26 0.4 0.2; echo "u 0"; echo f; echo "w 400"; echo "g n1"
  echo "x true"; echo "w 300"; } >"$W/off.script"
session off
ok "with float_handles off the strip is the app's" '[ -n "$(g n0)" ] && [ "$(g n0)" = "$(g n1)" ]'

[ "$fails" = 0 ] && echo "all float tests passed" || { echo "$fails failed"; exit 1; }
