#!/bin/sh
cd /boot/home/ta; P=/boot/system/develop/headers/private; mkdir -p stub/unicode
for h in uversion datefmt utmscale; do : > stub/unicode/$h.h; done
: > stub/ICUWrapper.h
for n in main fix combo; do
	mkdir -p o-$n $n; T=$n/src/preferences/time; ok=1
	for f in $T/*.cpp $n/src/kits/shared/DateTimeEdit.cpp; do
		g++-x86 -O2 -Wall -c $f -o o-$n/$(basename $f .cpp).o -I$T -I$n/headers/private/shared -Istub -I$P/interface -I$P/locale -I$P/shared -I$P/libroot/time -I$P/libroot -I$P/system -I$P/system/arch/x86 -I$P/kernel -I$P || { ok=0; echo "FAILED $f"; }
	done
	[ $ok = 1 ] && g++-x86 -o $n/Time o-$n/*.o -lbe -lbnetapi -lnetwork -lshared -llocalestub && rc -o $n/Time.rsrc $T/Time.rdef && xres -o $n/Time $n/Time.rsrc && mimeset -f $n/Time && md5sum $n/Time && nm -C $n/Time | grep -c "TimeZoneView::_SelectCurrentZone"
done
g++-x86 -o tt tt.cpp -lbe && echo tt built
