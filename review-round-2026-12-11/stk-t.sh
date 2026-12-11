#!/bin/sh
# stk-t.sh <tree> <arch> [x86]: build the ffmpeg stack before (stkold) and after review (stknew), then for each:
# MP3 file with each audio encoder, MP3 at 48/96 kHz, the encoder drain matrix (Flush, CloseFile only,
# ReleaseTrack before CloseFile). 2 s of 16-bit stereo 440 Hz = 88200 frames at 44.1 kHz.
cd ~/mct/aenc || exit 1
T=$1; A=$2; X=$3
SYS="%A/lib:/boot/home/config/non-packaged/lib:/boot/home/config/lib:/boot/system/non-packaged/lib:/boot/system/lib"
if [ "$X" = x86 ]; then P=~/config/non-packaged/add-ons/x86/media/plugins; RUN="setarch x86"; else P=~/config/non-packaged/add-ons/media/plugins; RUN=""; fi
mkdir -p $P
$RUN g++ -o stkgen-$A ~/stk/mcgen.cpp -lmedia -lbe 2>&1 | head -3
CHK=./mcachk; [ -x ./mcachk_g2 ] && [ "$A" != x86_64 ] && CHK=./mcachk_g2
for v in ${STKBUILD:-stkold stknew}; do
	sh mkbuild.sh $T $A ~/stk/$v.diff $v-$A $X 2>&1 | grep -v MediaClient
done
for v in stkold stknew; do
	echo "######## $v ($A)"
	cp $v-$A/ffmpeg $P/ffmpeg; export LIBRARY_PATH="$HOME/mct/aenc/$v-$A/lib:$SYS"
	O=stk-$v-$A; rm -rf $O; mkdir -p $O
	gen() { $RUN ./stkgen-$A "$@" 2>&1 | grep -v "^wrote\|Qavg\|frames left" | sort -u | tr '\n' ' ' | cut -c1-120; }
	CHKLIB=$LIBRARY_PATH; [ "$X" = x86 ] && CHKLIB="$HOME/mct/aenc/$v-x86_gcc2/lib:$SYS"
	chk() { LIBRARY_PATH=$CHKLIB $CHK $1 2>&1 | grep 'track\|ch0' | tr '\n' ' ' | sed 's/.*track [0-9]*, //' | cut -c1-80; }
	echo "-- MP3 file: audio encoders offered, in order: $(MCGEN_LIST=1 $RUN ./stkgen-$A $O/list.mp3 mp3 0 25 1 x zzz-list-all 2>/dev/null | grep "^encoder:" | sed "s/encoder: //" | tr "\n" ";")"
	for c in MP3 FLAC AAC AC-3; do o=$O/mp3-$c.mp3; m=$(gen $o mp3 0 25 2 x "$c"); printf "  mp3 %-5s %8s B %s| %s\n" $c "$(stat -c %s $o 2>/dev/null)" "${m:+[$m] }" "$(chk $o)"; done
	for r in 48000 96000; do o=$O/mp3-$r.mp3; m=$(MCGEN_RATE=$r gen $o mp3 0 25 2 x MP3); printf "  mp3 MP3 %5s Hz %8s B %s| %s\n" $r "$(stat -c %s $o 2>/dev/null)" "${m:+[$m] }" "$(chk $o)"; done
	echo "-- drain: Flush / CloseFile only / ReleaseTrack before CloseFile"
	for c in "mkv FLAC" "mkv AAC" "wav AC-3" "mkv MP3"; do set -- $c
		f=$O/f-$2.$1; n=$O/n-$2.$1; r=$O/r-$2.$1
		mf=$(gen $f $1 0 25 2 x $2); mn=$(MCGEN_NOFLUSH=1 gen $n $1 0 25 2 x $2); mr=$(MCGEN_NOFLUSH=1 MCGEN_RELEASE=1 gen $r $1 0 25 2 x $2)
		echo "  $1 $2: flush $(chk $f) ${mf:+[$mf]}"
		echo "  $1 $2: close $(chk $n) ${mn:+[$mn]}"
		echo "  $1 $2: release $(chk $r) ${mr:+[$mr]}"
	done
	rm -f $P/ffmpeg
done
echo "plugins left: $(ls -A $P | wc -l)"
