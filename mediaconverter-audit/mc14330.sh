#!/bin/bash
# mc14330.sh: Trac #14330 repro. One MediaConverter session converts the same input several times,
# changing the output file format between runs (no restart); every output is probed for its tracks.
# The input is copied as <name>.mka so no output overwrites it. Audio ${AUD:-Dolby Digital (AC-3)}, video MPEG-4.
# Each run waits until the status leaves "Conversion completed" and the list is empty again.
# env: AUD=<audio codec label> END=<end ms> WAIT=<s> TRACE=1
# usage: mc14330.sh <binary> <case> <input> "<format label>" ["<format label>" ...]
BIN=$1; CASE=$2; IN=$3; shift 3
H() { timeout 6 hey -o MediaConverter "$@" 2>/dev/null; }
killmc() { for p in $(ps | grep -E "^/boot/home/mct/bin/[M]ediaConverter" | awk '{print $(NF-3)}'); do kill -9 $p; done 2>/dev/null; sleep 1; }
G="of View 0 of View 2 of View 1 of Window 0"
MENU() { echo "of Menu 0 of View 0 of View $1 $G"; }
mark() { H set Mark of MenuItem "$2" $(MENU $1) to true; }
marked() { local n=$(H count MenuItem $(MENU $1)); for ((k=0;k<n;k++)); do [ "$(H get Mark of MenuItem $k $(MENU $1))" = true ] && H get Label of MenuItem $k $(MENU $1); done; }
settext() { local T="of View 0 of View $1 $G"; local n=$(H count Text $T); H set Text [0 to $n] $T; H set Text [0 to ${#2}] $T to "\"$2\""; }
R=/boot/home/mct/run/$CASE; O=/boot/home/mct/run/$CASE-out; rm -rf $R $O; mkdir -p $R $O
killmc; cp "$BIN" /boot/home/mct/bin/MediaConverter
/boot/home/mct/bin/MediaConverter > /tmp/mc-$CASE.log 2>&1 &
sleep 3; b=$(basename "$IN" | sed 's/\.[^.]*$//').mka; cp "$IN" $R/$b
n=0
for FMT in "$@"; do
	n=$((n+1)); mkdir -p $O/$n
	( cd $R; /boot/home/mct/mcrefs $b ); sleep 1
	r=$(mark 0 "$FMT"); [ -n "$r" ] && { echo "  no format '$FMT'; menu: $(n=$(H count MenuItem $(MENU 0)); for ((k=0;k<n;k++)); do echo -n "$(H get Label of MenuItem $k $(MENU 0))|"; done)"; continue; }
	H let Window 0 do fMTS > /dev/null; sleep 1
	mark 1 "${AUD:-Dolby Digital (AC-3)}" > /dev/null
	mark 2 "MPEG-4 video"
	[ -n "$END" ] && settext 6 "$END"
	echo "run $n: format='$(marked 0)' audio='$(marked 1)' video='$(marked 2)'"
	H let Window 0 do cVTB > /dev/null
	s=""; for i in $(seq ${WAIT:-120}); do sleep 1; s=$(H get Text of View 2 of Window 0); [ -n "$TRACE" ] && echo "    $i: $s / items $(H count Item of View MediaFileListView of Window 0)"; case "$s" in "Conversion completed"*) [ "$(H count Item of View MediaFileListView of Window 0)" = 0 ] && [ $i -gt 2 ] && break;; esac; done
	echo "  status '$s'"
	ls -A $R | grep -vx "$b" | while IFS= read -r f; do mv "$R/$f" $O/$n/; timeout 20 /boot/home/mct/mcprobe "$O/$n/$f" 2>/dev/null | cut -c1-70 | sed "s|$O/||; s/^/  out: /"; done
done
H quit > /dev/null; sleep 1; killmc
grep -av "^$" /tmp/mc-$CASE.log | grep -v "Last buffer" | sort | uniq -c | head -8 | sed 's/^/  log: /'
