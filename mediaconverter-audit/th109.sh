cd ~/mct/aenc
sh mkbuild.sh gatesrc x86_gcc2 ~/mct/aenc/th1.diff build-th-g2 2>&1 | grep -v MediaClient
sh mkbuild.sh gatesrc x86 ~/mct/aenc/th1.diff build-th-x86 x86 2>&1 | grep -v "MediaClient\|Message"
g++ -O2 -o mcpsnr_g2 mcpsnr.cpp -lmedia -lbe 2>&1 | head -3
P=~/config/non-packaged/add-ons/media/plugins; PX=~/config/non-packaged/add-ons/x86/media/plugins; mkdir -p $PX th; rm -f th/*
for b in stock thread; do
	[ $b = thread ] && { cp build-th-g2/ffmpeg $P/ffmpeg; cp build-th-x86/ffmpeg $PX/ffmpeg; }
	for v in MPEG-4 MPEG-2 MJPEG; do
		t0=$(date +%s); ./mcgen_g2 th/g2-$b-$v.mkv mkv 100 25 0 $v > /dev/null 2>&1; ~/mct/mcgen th/x86-$b-$v.mkv mkv 100 25 0 $v > /dev/null 2>&1
		for a in g2 x86; do echo "$b $a $v: $(stat -c %s th/$a-$b-$v.mkv) B $(./mcpsnr_g2 th/$a-$b-$v.mkv 2>&1 | grep -o '[0-9]* frames.*')"; done
	done
done
rm -f $P/ffmpeg $PX/ffmpeg; rmdir $PX ~/config/non-packaged/add-ons/x86/media ~/config/non-packaged/add-ons/x86 2>/dev/null
echo "109 plugins left: $(ls -A $P | wc -l)"
