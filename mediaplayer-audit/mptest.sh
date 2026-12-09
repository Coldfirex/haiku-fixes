#!/bin/bash
# mptest.sh: load test playlists into the stock MediaPlayer and count what it imported (3 entries each).
# If nothing is imported, MediaPlayer shows the synchronous "Nothing to Play" alert and its main window blocks.
T=/boot/home/mpt; rm -rf "${T:?}"; mkdir -p "$T/sub" "$T/Müsik"
src="/boot/system/data/sounds/Burg's Sparkly Tones/Burg's Sparkly Tones - Window open.ogg"
for n in a b c; do cp "$src" "$T/sub/$n.ogg"; done
A="$T/sub/a.ogg"; B="$T/sub/b.ogg"; C="$T/sub/c.ogg"
printf '%s\n%s\n%s\n' "$A" "$B" "$C" > $T/lf.m3u
printf '%s\r\n%s\r\n%s\r\n' "$A" "$B" "$C" > $T/crlf.m3u
printf '%s\n%s\n%s' "$A" "$B" "$C" > $T/nonl.m3u
printf 'a.ogg\nb.ogg\nc.ogg\n' > $T/sub/rel.m3u
cp $T/lf.m3u "$T/Müsik/lf.m3u"
printf '[playlist]\nFile1=%s\nFile2=%s\nFile3=%s\nNumberOfEntries=3\nVersion=2\n' "$A" "$B" "$C" > $T/lf.pls
printf '[playlist]\r\nFile1=%s\r\nFile2=%s\r\nFile3=%s\r\nNumberOfEntries=3\r\nVersion=2\r\n' "$A" "$B" "$C" > $T/crlf.pls
H() { timeout 4 hey "$@" 2>/dev/null; }
cd /boot/home
for f in ${@:-lf.m3u crlf.m3u nonl.m3u sub/rel.m3u Müsik/lf.m3u lf.pls crlf.pls}; do
	/boot/system/apps/MediaPlayer "$T/$f" > /dev/null 2>&1 &
	sleep 4
	titles=""; w=$(H MediaPlayer count Window | grep -oE ": [0-9]+ \(0x" | head -1 | grep -oE "[0-9]+" | head -1)
	for i in $(seq 0 $(( ${w:-1} - 1 ))); do titles="$titles[$(H MediaPlayer get Title of Window $i | grep -oE '"[^"]*"$' | tail -1)]"; done
	n=$(H MediaPlayer count PlaylistTrack of Window 0 | grep -oE ": [0-9]+ \(0x" | head -1 | grep -oE "[0-9]+" | head -1)
	echo "$f: imported ${n:-? (main window blocked)} of 3; windows: $titles"
	for p in $(ps | grep -E "[M]ediaPlayer|[h]ey " | awk '{print $(NF-3)}'); do kill -9 $p; done; sleep 1
done
