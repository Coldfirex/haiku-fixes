#!/bin/sh
# aenc.sh <tag>: write 2 s of 16-bit stereo audio with every writable format and audio
# encoder (mclsenc), then decode each file with mcprobe. Results: ~/mct/aenc/<tag>/.
cd ~/mct/aenc || exit 1
T=$1; rm -rf $T; mkdir -p $T
./mclsenc | while IFS="$(printf '\t')" read ext name; do
	case "$name" in
	*FLAC*) c=FLAC;; *AAC*) c=AAC;; *AC-3*) c=AC-3;; Raw*) c="Raw audio";; *) c="$name";;
	esac
	o=$T/$(echo "$ext-$c" | tr ' ' '_').$ext
	msg=$(timeout 60 $HOME/mct/mcgen $o $ext 0 25 2 x "$c" 2>&1 | tail -1); rc=$?
	size=$(stat -c %s $o 2>/dev/null || echo -)
	probe=$(timeout 60 $HOME/mct/mcprobe $o 2>&1 | grep -iE 'audio|frames|error' | tr '\n' ' ' | cut -c1-150)
	printf '%-5s %-10s size %-8s | %s | %s\n' "$ext" "$c" "$size" "$msg" "$probe"
done
