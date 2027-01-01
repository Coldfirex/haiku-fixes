cd /boot/home/ta; P=/boot/system/develop/headers/private; G=g++; A=x86_64; [ $(uname -m) = BePC ] && G=g++-x86 A=x86
mkdir -p stub/unicode; for h in uversion datefmt utmscale; do : > stub/unicode/$h.h; done; : > stub/ICUWrapper.h
for n in main c1 c2 fix; do
	mkdir -p o-$n; T=$n/src/preferences/time; ok=1
	for f in $T/*.cpp $n/src/kits/shared/DateTimeEdit.cpp; do
		$G -O2 -Wall -c $f -o o-$n/$(basename $f .cpp).o -I$T -I$n/headers/private/shared -Istub -I$P/interface -I$P/locale -I$P/shared -I$P/libroot/time -I$P/libroot -I$P/system -I$P/system/arch/$A -I$P/kernel -I$P 2> err.txt || { ok=0; echo "FAILED $f"; }
		case $f in */NetworkTimeView.cpp|*/ntp.cpp|*/TimeWindow.cpp) head -12 err.txt;; esac
	done
	[ $ok = 1 ] && $G -o $n/Time o-$n/*.o -lbe -lbnetapi -lnetwork -lshared -llocalestub && rc -o $n/Time.rsrc $T/Time.rdef && xres -o $n/Time $n/Time.rsrc && mimeset -f $n/Time && md5sum $n/Time
	echo "$n: GetServersToTry $(nm -C $n/Time | grep -c GetServersToTry)"
done
$G -o tt tt.cpp -lbe && $G -o mk mk.cpp -lbe && echo helpers built
