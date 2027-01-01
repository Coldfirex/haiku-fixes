# t1.sh main|fix : Network time tab, build in /boot/home/ta/$1/Time
cd /boot/home/ta; A=/boot/home/ta/$1/Time; N="/boot/home/config/settings/networktime settings"; V='View "Network time" of Window 0'
quitit(){ timeout 5 hey Time quit >/dev/null 2>&1; for i in 1 2 3 4 5 6; do pidof Time >/dev/null 2>&1 || break; sleep 1; [ $i = 6 ] && { echo "DID NOT QUIT"; kill -9 $(pidof Time); }; done; }
start(){ quitit; ($A >app.log 2>&1 &); sleep 4; ./tt key tabView 0x1d 0x1d 0x20; sleep 1; }
cnt(){ hey Time count Item of View serverList of Window 0 2>&1 | sed -n 's/.*"result".*: \(-*[0-9]*\).*/servers in the list: \1/p'; }
add(){ ./tt server "$1"; ./tt view "Network time" asrv; }
utc(){ date -u -s "2027-01-10 12:00:00" >/dev/null; }
now(){ echo "clock: $(date -u '+%F %T') UTC"; }
btn(){ ./tt get update Label; }
alert(){ timeout 5 hey Time get "Text[0 to 120]" of View _tv_ of Window 1 2>&1 | sed -n "s/.*.result. (B_STRING_TYPE) : /ALERT: /p"; for w in 1 2; do timeout 5 hey Time quit Window 1 >/dev/null 2>&1; done; sleep 1; }
socks(){ echo "file descriptors of the app: $(fdinfo $(pidof Time) 2>/dev/null | grep -c "^ *[0-9][0-9]* ")"; }
thr(){ ./tt threads $(pidof Time) ntpUpdate; }
echo "##### $1 $(md5sum $A | cut -c1-8)"
echo "== A fraction of a second (want +0.0)"; for m in good half; do utc; ./mk; python3 nsrv.py $m > s.log & sleep 1; $A --update | head -2; python3 -c "import time;print('$m: clock - 2027-06-01 = %+.2f s (server sent %s)'%(time.time()-1811808000, '+0.75' if '$m'=='half' else '+0.00'))"; kill %1 2>/dev/null; wait 2>/dev/null; done
echo "== B timeout text (want a timeout)"; utc; ./mk; python3 nsrv.py silent > s.log & sleep 1; $A --update; kill $! ; wait 2>/dev/null
echo "== C no settings file, Revert (want 3 servers, both on)"; quitit; rm -f "$N"; start; cnt; ./tt win chng; ./tt get revert Enabled; ./tt win rvrt; sleep 1; cnt; ./tt get tryAllServers Value; ./tt get synchronizeAtBoot Value; quitit; message "$N" 2>&1 | grep -v "^$" | head -9
echo "== D remove all, add one, synchronize (want default 0, clock 2027-06-01)"; rm -f "$N"; start; ./tt set tryAllServers 0; ./tt view "Network time" tras; for i in 1 2 3; do ./tt view "Network time" rsrv; done; cnt; add 127.0.0.1; cnt; utc; python3 nsrv.py good > s.log & sleep 1; ./tt view "Network time" sync; sleep 4; now; alert; btn; kill $! ; wait 2>/dev/null; quitit; message "$N" 2>&1 | grep -i "default\|server"
echo "== E empty list, synchronize (want a proper text)"; rm -f "$N"; start; for i in 1 2 3; do ./tt view "Network time" rsrv; done; ./tt view "Network time" sync; sleep 2; alert; btn; quitit; message "$N" 2>&1 | grep -i default; $A --update
echo "== F Stop 20 times (want no sockets left)"; quitit; ./mk; start; socks; python3 nsrv.py silent > s.log & p=$!; sleep 1; for i in $(seq 20); do ./tt view "Network time" sync; ./tt view "Network time" stps; done; echo "right after:"; thr; socks; sleep 5; echo "5 s later:"; thr; socks; btn; kill $p; wait 2>/dev/null
echo "== G Stop, then the answer comes (want the clock unchanged, no alert, 2027-01-10)"; utc; python3 nsrv.py half 1.5 > s.log & sleep 1; ./tt view "Network time" sync; btn; ./tt view "Network time" stps; sleep 4; now; alert; btn; wait 2>/dev/null
echo "== H Stop, synchronize again, first one fails late (want Stop shown until the second one is done)"; utc; python3 nsrv.py silent > s.log & p=$!; sleep 1; ./tt view "Network time" sync; sleep 1; ./tt view "Network time" stps; ./tt view "Network time" sync; sleep 1.8; btn; sleep 3; alert; btn; kill $p; wait 2>/dev/null
echo "== I change the list while it runs, 15 times"; for i in $(seq 15); do ./tt view "Network time" sync; for j in 1 2 3; do ./tt view "Network time" rsrv; done; ./tt view "Network time" rstl; ./tt view "Network time" stps; done; sleep 4; cnt; btn; echo "still running: $(pidof Time)"
echo "== J control, normal synchronization from the app (want 2027-06-01)"; quitit; ./mk; start; utc; python3 nsrv.py good > s.log & p=$!; sleep 1; ./tt view "Network time" sync; sleep 2; now; alert; btn; kill $p; wait 2>/dev/null; quitit
echo "##### end $1"
