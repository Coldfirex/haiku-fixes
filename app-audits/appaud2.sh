#!/bin/bash
# appaud2.sh: the tests of appaud.sh that need a window by title, the FTP
# port, and team ids (appaud.sh run 1 sent to the wrong window and port).
A=~/appaud; T=$A/t; cd $A
crashes() { grep -c "$1.*entered the debugger" /var/log/syslog; }
# kill a test app by team id: the first all-digit field after the command
killapp() { for t in $(ps | awk -v n="$1" 'index($1, n) { for (i = 2; i <= NF; i++) if ($i ~ /^[0-9]+$/) { print $i; break } }'); do kill -9 $t; done; sleep 1; }
g++ -o $T/stsend $T/stsend.cpp -lbe && echo stsend ok

echo "== CodyCam: which port FtpClient connects to (fake server on 21 and on 5376 = 21 byte-swapped)"
for p in 21 5376; do
	python3 $T/ftpfake.py drop-after-stor $p > $A/fake$p.log 2>&1 & F=$!; sleep 1
	echo "-- fake server on port $p"; $T/ccupload ftp 127.0.0.1 user pw | grep -v "^after"
	kill $F 2>/dev/null; wait $F 2>/dev/null; sed 's/^/   server: /' $A/fake$p.log | head -12
done
echo; echo "== CodyCam: server closes during a multi-line greeting (port 5376)"
python3 $T/ftpfake.py multiline-close 5376 & F=$!; sleep 1
$T/ccupload ftp 127.0.0.1 user pw; kill $F 2>/dev/null; wait $F 2>/dev/null

echo; echo "== StyledEdit: message leak per selection"
killapp StyledEdit; mkdir -p $A/st; printf 'foo a\n' > $A/st/a.txt; printf 'foo b\n' > $A/st/b.txt
StyledEdit $A/st/a.txt >/dev/null 2>&1 & sleep 3
$T/stsend application/x-vnd.Haiku-StyledEdit a.txt SALL 1000
$T/stsend application/x-vnd.Haiku-StyledEdit a.txt SALL 50000
killapp StyledEdit

echo; echo "== StyledEdit: Replace all in all windows"
printf 'foo a\n' > $A/st/a.txt
StyledEdit $A/st/a.txt $A/st/b.txt >/dev/null 2>&1 & sleep 3
timeout 20 $T/stsend application/x-vnd.Haiku-StyledEdit a.txt mrea 1 FindText=foo ReplaceText=foofoo casesens=false allwindows=true
timeout 15 $T/mccpu StyledEdit 1000 5 | tail -3
killapp StyledEdit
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
