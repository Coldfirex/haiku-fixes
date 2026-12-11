#!/bin/bash
# mptest2.sh <MediaPlayer binary>: load test playlists (3 entries each) and count what was imported via hey.
# "blocked" = the main window is held by the "Nothing to Play"/"error" alert, i.e. nothing usable was imported.
BIN=${1:-/boot/system/apps/MediaPlayer}
R=/boot/home/ptest/run; mkdir -p $R; cp "$BIN" $R/MediaPlayer
T=/boot/home/mpt; rm -rf "${T:?}"; mkdir -p "$T/sub" "$T/sub2" "$T/Müsik"
src="/boot/system/data/sounds/Burg's Sparkly Tones/Burg's Sparkly Tones - Window open.ogg"
for n in a b c; do cat "$src" > "$T/sub/$n.ogg"; done
A="$T/sub/a.ogg"; B="$T/sub/b.ogg"; C="$T/sub/c.ogg"
printf '%s\n%s\n%s\n' "$A" "$B" "$C" > $T/lf.m3u
printf '%s\r\n%s\r\n%s\r\n' "$A" "$B" "$C" > $T/crlf.m3u
printf '%s\n%s\n%s' "$A" "$B" "$C" > $T/nonl.m3u
printf 'a.ogg\nb.ogg\nc.ogg\n' > $T/sub/rel.m3u
printf '../sub/a.ogg\n../sub/b.ogg\n../sub/c.ogg\n' > $T/sub2/parent.m3u
cp $T/lf.m3u "$T/Müsik/lf.m3u"
cp $T/lf.m3u "$T/UPPER.M3U"
printf '\xEF\xBB\xBF%s\r\n%s\r\n%s\r\n' "$A" "$B" "$C" > $T/bom.m3u8
printf '#EXTM3U\n\n#EXTINF:1,a\n%s\n\n%s\n   \n%s\n\n' "$A" "$B" "$C" > $T/blank.m3u
{ printf '#'; head -c 5000 /dev/zero | tr '\0' x; printf '\n%s\n%s\n%s\n' "$A" "$B" "$C"; } > $T/long.m3u
printf '[playlist]\nFile1=%s\nFile2=%s\nFile3=%s\nNumberOfEntries=3\nVersion=2\n' "$A" "$B" "$C" > $T/lf.pls
printf '[playlist]\r\nFile1=%s\r\nFile2=%s\r\nFile3=%s\r\nNumberOfEntries=3\r\nVersion=2\r\n' "$A" "$B" "$C" > $T/crlf.pls
printf '[playlist]\n=x\n12=y\nFile1=%s\n1=z\nFile2=%s\nFile3=%s\n' "$A" "$B" "$C" > $T/odd.pls
printf '[playlist]\nFile1=%s\nLength1=5\nFile2=%s\nLength2=-1\nFile3=%s\n' "$A" "$B" "$C" > $T/len.pls
H() { timeout 4 hey "$@" 2>/dev/null; }
num() { grep -oE ": [0-9]+ \(0x" | head -1 | grep -oE "[0-9]+" | head -1; }
cd /boot/home
for f in lf.m3u crlf.m3u nonl.m3u sub/rel.m3u sub2/parent.m3u Müsik/lf.m3u UPPER.M3U bom.m3u8 blank.m3u long.m3u lf.pls crlf.pls odd.pls len.pls; do
	for a in a b c; do rmattr Media:Length $T/sub/$a.ogg 2>/dev/null; done
	$R/MediaPlayer "$T/$f" > /tmp/mp.out 2>&1 &
	pid=$!; sleep 4
	n=$(H MediaPlayer count PlaylistTrack of Window 0 | num)
	extra=""
	if [ "$f" = len.pls ]; then
		extra=" Media:Length a=$(catattr -d Media:Length $T/sub/a.ogg 2>/dev/null | od -An -tu8 | tr -d ' ') b=$(catattr -d Media:Length $T/sub/b.ogg 2>/dev/null | od -An -tu8 | tr -d ' ')"
	fi
	alive=yes; kill -0 $pid 2>/dev/null || alive="NO (crashed/exited)"
	echo "$f: ${n:-blocked} of 3; running: $alive$extra"
	for p in $(ps | grep -E "[p]test/run/MediaPlayer|[h]ey " | awk '{print $(NF-3)}'); do kill -9 $p; done; sleep 1
done 2>/dev/null
