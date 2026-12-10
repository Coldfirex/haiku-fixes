#!/bin/bash
# appaud.sh: StyledEdit, Expander and CodyCam audit tests (VM 108, x86_64).
# Needs ~/appaud/{src,t} (the apps' sources from upstream/main, these tools).
# Starts the apps as the user would (system copies); nothing is installed.
A=~/appaud; T=$A/t; cd $A
crashes() { grep -c "$1.*entered the debugger" /var/log/syslog; }
killapp() { for t in $(ps | awk -v n="$1" '$1 ~ n {print $2}'); do kill -9 $t; done; }
echo "== build"
g++ -o $T/stsend $T/stsend.cpp -lbe && echo stsend ok
g++ -o $T/mccpu $T/mccpu.cpp -lbe && echo mccpu ok
C=$A/src/codycam
g++ -o $T/ccupload -I$C $T/ccupload.cpp $C/FtpClient.cpp $C/SftpClient.cpp \
	$C/SpawningUploadClient.cpp $C/FileUploadClient.cpp -lbe -lbnetapi \
	-llocalestub -lstdc++ 2>&1 | grep -v "warning\|note:\|^\s" | head -5
ls -la $T/ccupload | awk '{print "ccupload", $5}'

echo; echo "== CodyCam: SftpClient server parsing"
for s in example.com example.com:2222 :22; do $T/ccupload sftp-host $s; done
echo; echo "== CodyCam: delete an SftpClient that never connected"
$T/ccupload sftp-delete
echo; echo "== CodyCam: FTP server closes during a multi-line greeting"
python3 $T/ftpfake.py multiline-close 21 & F=$!; sleep 1
$T/ccupload ftp 127.0.0.1 user pw; kill $F 2>/dev/null; wait $F 2>/dev/null
echo; echo "== CodyCam: FTP server drops the control connection at STOR"
python3 $T/ftpfake.py drop-after-stor 21 & F=$!; sleep 1
$T/ccupload ftp 127.0.0.1 user pw; kill $F 2>/dev/null; wait $F 2>/dev/null

echo; echo "== StyledEdit: Find window of a closed document (guarded heap)"
killapp StyledEdit; mkdir -p $A/st; cd $A/st; printf 'foo a\n' > a.txt; printf 'foo b\n' > b.txt
c0=$(crashes StyledEdit)
env LD_PRELOAD=/boot/system/lib/libroot_debug.so MALLOC_DEBUG=g StyledEdit $A/st/a.txt $A/st/b.txt >/dev/null 2>&1 &
sleep 4
echo "windows: $(hey StyledEdit count Window | grep -o '[0-9]*' | tail -1)"
timeout 5 hey StyledEdit 'MEfi' of Window "a.txt" >/dev/null; sleep 1
timeout 5 hey StyledEdit 'MFcl' of Window "a.txt" >/dev/null; sleep 1
echo "after closing a.txt: windows $(timeout 5 hey StyledEdit count Window | grep -o '[0-9]*' | tail -1)"
timeout 5 hey StyledEdit 'msea' of Window "Find" >/dev/null; sleep 3
echo "new StyledEdit crashes: $(( $(crashes StyledEdit) - c0 ))"
grep "StyledEdit.*entered the debugger" /var/log/syslog | tail -1
killapp StyledEdit; sleep 1

echo; echo "== StyledEdit: message leak per selection (no guarded heap)"
printf 'foo a\n' > a.txt
StyledEdit $A/st/a.txt >/dev/null 2>&1 & sleep 3
$T/stsend application/x-vnd.Haiku-StyledEdit 0 SALL 1000
$T/stsend application/x-vnd.Haiku-StyledEdit 0 SALL 50000
killapp StyledEdit; sleep 1

echo; echo "== StyledEdit: Replace all in all windows (uninitialized allwindows)"
printf 'foo a\n' > a.txt; printf 'foo b\n' > b.txt
StyledEdit $A/st/a.txt $A/st/b.txt >/dev/null 2>&1 & sleep 3
$T/stsend application/x-vnd.Haiku-StyledEdit 0 mrea 1 FindText=foo ReplaceText=foofoo casesens=false allwindows=true
$T/mccpu StyledEdit 1000 5 | tail -3
killapp StyledEdit; sleep 1

echo; echo "== Expander: file name with \$(...) in a .gz"
killapp Expander; X=$A/ex; rm -rf $X; mkdir -p $X/dest; cd $X
echo hello > plain; gzip -c plain > 'x$(touch PWNED).gz'
Expander "$X/x\$(touch PWNED).gz" >/dev/null 2>&1 & sleep 3
timeout 5 hey Expander 'mEXP' of Window 0 >/dev/null; sleep 4
ls -1 $X; killapp Expander; sleep 1

echo; echo "== Expander: .gz and .bz2 with a destination folder"
cd $X; rm -f x* PWNED; gzip -c plain > a.gz; bzip2 -c plain > b.bz2
for f in a.gz b.bz2; do
	Expander $X/$f $X/dest >/dev/null 2>&1 & sleep 3
	timeout 5 hey Expander 'mEXP' of Window 0 >/dev/null; sleep 4; killapp Expander; sleep 1
done
echo "source folder:"; ls -1 $X; echo "destination folder:"; ls -1 $X/dest

echo; echo "== Expander: .gz rule with a space in the path (the rule's command, run as Expander runs it)"
mkdir -p "$X/gz test"; gzip -c plain > "$X/gz test/my file.gz"
cmd=$(printf '%s' 'gunzip -c %s > `echo %s | sed '"'"'s/.gz$//g'"'"'`' | sed "s|%s|\"$X/gz test/my file.gz\"|g")
echo "cmd: $cmd"; (cd $X/dest && /bin/sh -c "$cmd"; echo "exit $?")

echo; echo "== Expander: settings file with a long name length"
SF=~/config/settings/expander/settings; [ -f $SF ] && cp $SF $A/expander-settings.bak && echo "backed up settings"
mkdir -p ~/config/settings/expander
python3 -c "
import struct,sys
d=bytes([1,0,1,0x63,0])+struct.pack('<iqi',3,1,4000)+b'A'*4000+bytes([1,0])+struct.pack('<ff',50,50)
open(sys.argv[1],'wb').write(d)" $SF
c0=$(crashes Expander)
Expander >/dev/null 2>&1 & sleep 4
echo "new Expander crashes: $(( $(crashes Expander) - c0 ))"; grep "Expander.*entered the debugger" /var/log/syslog | tail -1
killapp Expander; sleep 1
if [ -f $A/expander-settings.bak ]; then cp $A/expander-settings.bak $SF; echo "settings restored"; else rm -f $SF; echo "test settings removed"; fi

echo; echo "== Expander: zip with 20000 files, unzip alone vs Expander"
cd $X; rm -rf big.zip u1 u2; python3 -c "
import zipfile
with zipfile.ZipFile('big.zip','w') as z:
    for i in range(20000): z.writestr('d/f%05d.txt' % i, 'x')"
mkdir u1 u2; s=$(date +%s%N); (cd u1 && unzip -o -q ../big.zip); e=$(date +%s%N); echo "unzip -q: $(( (e-s)/1000000 )) ms"
s=$(date +%s%N); (cd u1 && unzip -o ../big.zip > /dev/null); e=$(date +%s%N); echo "unzip (listing to /dev/null): $(( (e-s)/1000000 )) ms"
s=$(date +%s%N); Expander $X/big.zip $X/u2 >/dev/null 2>&1 & sleep 2; timeout 5 hey Expander 'mEXP' of Window 0 >/dev/null
while ps | grep -q "^/boot/system/apps/Expander"; do sleep 0.5; [ $(( ($(date +%s%N)-s)/1000000000 )) -gt 300 ] && break; done
e=$(date +%s%N); echo "Expander: $(( (e-s)/1000000 )) ms (incl. 2 s start), files: $(ls $X/u2/d | wc -l)"
killapp Expander
echo; echo "== done"
