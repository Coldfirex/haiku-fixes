#!/bin/bash
# mcrun.sh: drive MediaConverter through scripting (hey) and probe what it wrote.
# usage: mcrun.sh <binary> <case> [options] -- <input files>
# options (applied in this order):
#   -f "<format label>"  -a "<audio codec label>"  -v "<video codec label>"
#   -s <list index to select>  -S <start ms>  -E <end ms>
#   -q <video quality 1-100>  -Q <audio quality 1-100>
#   -B "<cmd>"  shell command run just before the start ($R is the run folder)
#   -A "<cmd>"  shell command run 1 s after the start (e.g. reselect during a run)
#   -T <seconds>  give up waiting for the end after this long (default 600)
#   -c <seconds>  cancel this long after starting (else wait for the end)
#   -k  keep MediaConverter running afterwards
# Inputs are copied to ~/mct/run/<case>/ so the output lands there too.
BIN=$1; CASE=$2; shift 2
FMT=""; AC=""; VC=""; SEL=""; START=""; END=""; VQ=""; AQ=""; CANCEL=""; KEEP=""; AFTER=""; BEFORE=""; MAXT=600
while [ "$1" != "--" ]; do
	case $1 in
	-f) FMT=$2; shift;; -a) AC=$2; shift;; -v) VC=$2; shift;;
	-s) SEL=$2; shift;; -S) START=$2; shift;; -E) END=$2; shift;;
	-q) VQ=$2; shift;; -Q) AQ=$2; shift;; -c) CANCEL=$2; shift;; -k) KEEP=1;;
	-A) AFTER=$2; shift;; -B) BEFORE=$2; shift;; -T) MAXT=$2; shift;;
	*) echo "bad option $1"; exit 1;;
	esac
	shift
done
shift
H() { timeout 6 hey -o MediaConverter "$@" 2>/dev/null; }
killmc() { for p in $(ps | grep -E "^/boot/home/mct/bin/[M]ediaConverter|/[M]ediaConverter$" | awk '{print $(NF-3)}'); do kill -9 $p; done 2>/dev/null; sleep 1; }
G="of View 0 of View 2 of View 1 of Window 0"
MENU() { echo "of Menu 0 of View 0 of View $1 $G"; }
LIST="of View MediaFileListView of Window 0"
mark() { # mark <menu index> <label>
	r=$(H set Mark of MenuItem "$2" $(MENU $1) to true)
	[ -z "$r" ] || echo "  WARN: could not mark '$2' in menu $1: $r"
}
gettext() { local T="of View 0 of View $1 $G"; local n=$(H count Text $T); H get Text [0 to $n] $T; }
settext() { local T="of View 0 of View $1 $G"; local n=$(H count Text $T); H set Text [0 to $n] $T; H set Text [0 to ${#2}] $T to "\"$2\""; }
R=/boot/home/mct/run/$CASE; rm -rf $R; mkdir -p $R /boot/home/mct/bin
killmc; cp "$BIN" /boot/home/mct/bin/MediaConverter
/boot/home/mct/bin/MediaConverter > /tmp/mc-$CASE.log 2>&1 &
sleep 3
INPUTS=""
for f in "$@"; do cp "$f" $R/; INPUTS="$INPUTS $(basename "$f")"; done
( cd $R; /boot/home/mct/mcrefs $INPUTS )
sleep 1
[ -n "$FMT" ] && { mark 0 "$FMT"; H let Window 0 do fMTS > /dev/null; sleep 1; }
[ -n "$AC" ] && mark 1 "$AC"
[ -n "$VC" ] && mark 2 "$VC"
[ -n "$SEL" ] && { H set Selection $SEL $LIST to true > /dev/null; sleep 1; }
[ -n "$START" ] && settext 5 "$START"
[ -n "$END" ] && settext 6 "$END"
[ -n "$VQ" ] && H let Window 0 do vQCG with "be:value=int32($VQ)" > /dev/null
[ -n "$AQ" ] && H let Window 0 do aQCG with "be:value=int32($AQ)" > /dev/null
marked() { local n=$(H count MenuItem $(MENU $1)); for ((k=0;k<n;k++)); do [ "$(H get Mark of MenuItem $k $(MENU $1))" = true ] && H get Label of MenuItem $k $(MENU $1); done; }
echo "case $CASE: inputs:$INPUTS"
echo "  format='$(marked 0)' audio='$(marked 1)' video='$(marked 2)' start=$(gettext 5) end=$(gettext 6)"
echo "  sliders: '$(H get Label of View VSlider of Window 0)' '$(H get Label of View ASlider of Window 0)'"
[ -n "$BEFORE" ] && eval "$BEFORE"
t0=$(date +%s)
H let Window 0 do cVTB > /dev/null
[ -n "$AFTER" ] && { sleep 1; eval "$AFTER"; }
if [ -n "$CANCEL" ]; then sleep $CANCEL; H let Window 0 do cVTB > /dev/null; fi
status=""
for i in $(seq $MAXT); do
	sleep 1
	status=$(H get Text of View 2 of Window 0)
	case "$status" in "Conversion completed"*|"Conversion cancelled") break;; esac
	if ! ps | grep -q "^/boot/home/mct/bin/[M]ediaConverter"; then status="DEAD (process gone)"; break; fi
	if [ -z "$(H count View of Window 0)" ]; then status="DEAD/HUNG (no scripting reply; last '$status')"; break; fi
	if [ "$(H count Window)" -gt 1 ] 2>/dev/null; then echo "  alert: '$(H get Title of Window 1)' (closed by the script)"; H quit Window 1 > /dev/null; fi
done
echo "  status after $(( $(date +%s) - t0 )) s: '$status'; file line: '$(H get Text of View 3 of Window 0)'"
echo "  list items left: $(H count Item $LIST); sliders now: '$(H get Label of View VSlider of Window 0)' '$(H get Label of View ASlider of Window 0)'"
[ -d $R ] && ls -A $R | grep -vxF -f <(printf '%s\n' $INPUTS) | while read f; do
	timeout 20 /boot/home/mct/mcprobe "$R/$f" 2>/dev/null | sed "s|$R/||; s/^/  out: /"
done
[ -z "$KEEP" ] && { H quit > /dev/null; sleep 1; killmc; }
grep -av "^$" /tmp/mc-$CASE.log | grep -v "Last buffer" | sort | uniq -c | head -8 | sed 's/^/  log: /'
