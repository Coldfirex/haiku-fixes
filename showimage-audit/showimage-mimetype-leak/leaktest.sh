#!/bin/sh
# leaktest.sh <variant>: Open with menu contents after load and after browsing 20 images; clean quit.
V=$1; B=~/showimg/v/$V/ShowImage
crashes() { grep -c "ShowImage.*entered the debugger" /var/log/syslog; }
c0=$(crashes)
env LD_PRELOAD=/boot/system/lib/libroot_debug.so MALLOC_DEBUG=g $B ~/sitest/img00.jpg >/dev/null 2>&1 &
sleep 6
w=1; timeout 5 hey ShowImage get Title of Window 1 2>/dev/null | grep -q sitest || w=0
owm() { timeout 5 hey ShowImage count MenuItem of Menu 2 of Menu File of MenuBar of Window $w 2>/dev/null | grep result | sed 's/.*: //'; }
lab() { timeout 5 hey ShowImage get Label of MenuItem 0 of Menu 2 of Menu File of MenuBar of Window $w 2>/dev/null | grep result | sed 's/.*: //'; }
echo "$V after load: Open with has $(owm) items, first $(lab)"
for i in $(seq 1 20); do timeout 5 hey ShowImage mFLN of Window $w >/dev/null 2>&1; sleep 0.5; done
sleep 2
echo "$V after 20 images: Open with has $(owm) items, first $(lab), at $(timeout 5 hey ShowImage get Title of Window $w 2>/dev/null | grep result | sed 's/.*sitest.//')"
timeout 10 hey ShowImage quit >/dev/null 2>&1; sleep 4
echo "$V running after quit: $(ps | grep -c "^/boot/home/showimg/v/$V/ShowImage"), new crashes: $(( $(crashes) - c0 ))"
