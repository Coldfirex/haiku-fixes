cd ~/mct/aenc
sh mkbuild.sh gatesrc x86_gcc2 ~/mct/aenc/ek1.diff build-ek-g2 2>&1 | grep -v MediaClient
sh mkbuild.sh gatesrc x86 ~/mct/aenc/ek1.diff build-ek-x86 x86 2>&1 | grep -v "MediaClient\|Message"
setarch x86 g++ -o mclsenc2 mclsenc2.cpp -lmedia -lbe 2>&1 | head -3
P=~/config/non-packaged/add-ons/media/plugins; PX=~/config/non-packaged/add-ons/x86/media/plugins; mkdir -p $PX
SYS="%A/lib:/boot/home/config/non-packaged/lib:/boot/home/config/lib:/boot/system/non-packaged/lib:/boot/system/lib"
echo "== x86 stock"; ./mclsenc2 | grep "wav\|ogg"
cp build-ek-x86/ffmpeg $PX/ffmpeg; echo "== x86 patched"; LIBRARY_PATH="$HOME/mct/aenc/build-ek-x86/lib:$SYS" ./mclsenc2
rm -f $PX/ffmpeg; rmdir $PX ~/config/non-packaged/add-ons/x86/media ~/config/non-packaged/add-ons/x86 2>/dev/null
echo "109 plugins left: $(ls -A $P | wc -l)"
