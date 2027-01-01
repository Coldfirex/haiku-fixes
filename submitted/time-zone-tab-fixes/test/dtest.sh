# fixtest.sh main|fix : clock tests of the Time preferences app, build in /boot/home/ta/$1/Time
cd /boot/home/ta; A=/boot/home/ta/$1/Time; BITS=$(getconf LONG_BIT 2>/dev/null)
D(){ date "+   $1 local %F %H:%M:%S %Z %z"; }
quitit(){ hey Time quit >/dev/null 2>&1; for i in 1 2 3 4 5; do ps | grep -q "/Time$" || break; sleep 1; done; }
start(){ quitit; ($A >app.log 2>&1 &); sleep 4; [ "$1" = z ] && ./tt key tabView 0x1d 0x20; sleep 1; }
utc(){ date -u -s "2027-01-10 12:00:00" >/dev/null; }
sl(){ date -s "$1" >/dev/null; }
rev(){ ./tt get revert Enabled; ./tt win rvrt; sleep 1; ./tt clock "$1"; D; }
echo "##### build $1: $(md5sum $A)"; start; ps | grep "/Time$"; ./tt get localTime Value
start z; ./tt key cityList 0x01 0x1f 0x1d; sleep 1; ./tt key cityList 0x1f 0x1f 0x1f 0x1f 0x1f 0x0a; sleep 1; D "zone at start (want -0400)"
echo "== D local mode, other zone -> Revert (want 0)"; ./tt set localTime 1; ./tt win _rtc; utc; start z; ./tt mark; D before; ./tt key cityList 0x01 0x1f 0x1f 0x1f 0x1f 0x1f 0x1f 0x1f 0x1f 0x0a; sleep 1; ./tt clock "zone set"; D; rev Revert
D end; quitit
