# revloop.sh NAME: how often is Revert still enabled after a Revert (RTC mode changed and reverted)
cd /boot/home/ta; A=/boot/home/ta/$1/Time; n=0; on=0
q(){ hey Time quit >/dev/null 2>&1; for i in 1 2 3 4 5 6; do ps | grep -q "ta/.*[T]ime" || break; sleep 1; done; }
q; ($A >app.log 2>&1 &); sleep 4; ./tt key tabView 0x1d 0x20; sleep 1; ./tt set greenwichMeanTime 1; ./tt win _rtc; sleep 1
while [ $n -lt 12 ]; do q; ($A >app.log 2>&1 &); sleep 3.$n; ./tt key tabView 0x1d 0x20; sleep 1
 ./tt set localTime 1; ./tt win _rtc; sleep 1; b=$(./tt get revert Enabled); ./tt win rvrt; sleep 1; a=$(./tt get revert Enabled); case $a in *true*) on=$((on+1));; esac; n=$((n+1)); done
echo "$1: last before=$b, Revert still enabled after Revert: $on of $n"; q
