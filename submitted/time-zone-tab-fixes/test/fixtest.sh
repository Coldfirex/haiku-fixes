# fixtest.sh main|fix : clock tests of the Time preferences app, build in /boot/home/ta/$1/Time
cd /boot/home/ta; A=/boot/home/ta/$1/Time; BITS=$(getconf LONG_BIT 2>/dev/null)
D(){ date "+   $1 local %F %H:%M:%S %Z %z"; }
quitit(){ hey Time quit >/dev/null 2>&1; for i in 1 2 3 4 5; do ps | grep -q "/Time$" || break; sleep 1; done; }
start(){ quitit; ($A >app.log 2>&1 &); sleep 4; [ "$1" = z ] && ./tt key tabView 0x1d 0x20; sleep 1; }
utc(){ date -u -s "2027-01-10 12:00:00" >/dev/null; }
sl(){ date -s "$1" >/dev/null; }
rev(){ ./tt get revert Enabled; ./tt win rvrt; sleep 1; ./tt clock "$1"; D; }
echo "##### build $1: $(md5sum $A)"; start; ps | grep "/Time$"; ./tt get localTime Value
./tt set localTime 1; ./tt win _rtc
start z; ./tt key cityList 0x01 0x1f 0x1d; sleep 1; ./tt key cityList 0x1f 0x1f 0x1f 0x1f 0x1f 0x0a; sleep 1; D "zone at start (want -0400)"
echo "== A local -> GMT -> Revert (want 0)"; utc; start z; ./tt mark; ./tt set greenwichMeanTime 1; ./tt win _rtc; sleep 1; ./tt clock GMT; rev Revert; ./tt get localTime Value
echo "== B GMT -> local -> Revert (want 0)"; ./tt set greenwichMeanTime 1; ./tt win _rtc; utc; start z; ./tt mark; ./tt set localTime 1; ./tt win _rtc; sleep 1; ./tt clock local; rev Revert; ./tt get greenwichMeanTime Value
echo "== D local mode, other zone -> Revert (want 0)"; ./tt set localTime 1; ./tt win _rtc; utc; start z; ./tt mark; D before; ./tt key cityList 0x01 0x1f 0x1f 0x1f 0x1f 0x1f 0x1f 0x1f 0x1f 0x0a; sleep 1; ./tt clock "zone set"; D; rev Revert
echo "== E corrected by 1 h outside, Revert (want +3600)"; utc; start; ./tt mark; date -u -s "2027-01-10 13:00:00" >/dev/null; ./tt clock corrected; ./tt win chng; rev Revert
echo "== F day changed here, Revert (want 0)"; utc; start; ./tt mark; ./tt key dateEdit 0x1e; sleep 1; ./tt clock changed; rev Revert; ./tt get revert Enabled
echo "== G day changed and local -> GMT, Revert (want 0)"; utc; start z; ./tt mark; ./tt key dateEdit 0x1e; ./tt set greenwichMeanTime 1; ./tt win _rtc; sleep 1; ./tt clock changed; rev Revert; ./tt get localTime Value
echo "== H nothing changed, Revert (want 0)"; utc; start; ./tt mark; rev Revert
echo "== Feb 29, year up (want 2029-02-28), year down (2027-02-28)"
for k in 0x1e 0x1f; do sl "2028-02-29 12:00:00"; start; ./tt key dateEdit 0x1c; sleep 1; ./tt key dateEdit $k; sleep 2; D after; done
echo "== year below 1970 (want the clock in 1970, not later or earlier)"; sl "1970-06-15 12:00:00"; start; ./tt key dateEdit 0x1c; ./tt key dateEdit 0x1f; sleep 2; D after
echo "== year up from 2037 (32-bit: want no change, 2037 shown)"; sl "2037-06-15 12:00:00"; start; ./tt key dateEdit 0x1c; ./tt key dateEdit 0x1e; sleep 2; D after; screenshot -s y2037-$1.png
echo "== minute hand from 30 to just left of 12 (want 10:00, 23:00)"
for h in 10 23; do sl "2028-03-10 $h:30:00"; start; ./tt mouse analogClock d 100 170 m 60 100 m 98 10 u 98 10; sleep 2; D after; done
echo "== control, minute hand to 45"; sl "2028-03-10 23:30:00"; start; ./tt mouse analogClock d 100 170 m 10 100 u 10 100; sleep 2; D after
quitit; echo "##### end $1"
