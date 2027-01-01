# zonetest.sh NAME : Time zone tab tests, build in /boot/home/ta/NAME/Time
cd /boot/home/ta; A=/boot/home/ta/$1/Time; SET=/boot/home/config/settings; Z="$SET/Time settings"
Dt(){ echo "   $1 zone: $(strings -n 2 "$Z" 2>&1 | tail -1) $(date +%z)"; }
quitit(){ hey Time quit >/dev/null 2>&1; for i in 1 2 3 4 5 6; do ps | grep -q "ta/.*[T]ime" || break; sleep 1; done; }
start(){ quitit; ($A >app.log 2>&1 &); sleep 4; ./tt key tabView 0x1d 0x20; sleep 1; }
utc(){ date -u -s "2027-01-10 12:00:${1:-05}" >/dev/null; }
mode(){ ./tt set $1 1; ./tt win _rtc; sleep 1; }
sel(){ echo "   $1: $(./tt get cityList Selection)"; }
st(){ echo "   $1: $(./tt get currentTime Hidden) $(./tt get previewTime Hidden)"; }
but(){ echo "   $1: $(./tt get setTimeZone Enabled) $(./tt get revert Enabled)"; }
shot(){ screenshot -s z-$N-$1.png; }
N=$1
echo "##### build $1: $(md5sum $A)"; utc; start; ps | grep "[T]ime "; ls -l "$Z" 2>&1
mode greenwichMeanTime
echo "== R2 zone not in the list (as installed): set one, Revert (want the first zone again)"
start; Dt start; sel start; shot fresh
./tt key cityList 0x01 0x1f 0x1d; sleep 1; ./tt key cityList 0x1f 0x1f 0x0a; sleep 2; Dt set; but "set, want Set false Revert true"; shot set
./tt win rvrt; sleep 1; Dt "Revert"; but "want Revert false"; shot reverted
echo "== prepare: set a zone in America"; start; ./tt key cityList 0x01 0x1f 0x1d; sleep 1; ./tt key cityList 0x1f 0x1f 0x1f 0x1f 0x1f 0x0a; sleep 1; Dt now; quitit
echo "== P1 first pick in GMT mode (want start + 1)"; utc; start; sel start; shot start; ./tt key cityList 0x1f; sel "at once"; sleep 2; sel "after 2 s"; but "want Set true"
echo "== P0 pick right after the start (want start + 1)"; utc; start; sel start; ./tt key cityList 0x1f; sel "at once"; sleep 2; sel "after 2 s"
echo "== P2 pick, then the minute changes (want the same number)"; utc 50; ./tt key cityList 0x1f; sleep 2; sel picked; ./tt key cityList 0x1f; sleep 2; sel "picked again"; sleep 9; sel "after the minute change"; date -u "+   %H:%M:%S"
echo "== S header selected (want Set false)"; mode localTime; start; ./tt key cityList 0x1f; sleep 1; but "zone (want true)"; ./tt key cityList 0x01; sleep 1; but region; ./tt key cityList 0x0a; sleep 1; Dt "Enter on a region"; mode greenwichMeanTime
echo "== R1 set a zone, Revert (want Revert true, then the old zone)"; start; Dt old; sel old; ./tt key cityList 0x1f; ./tt key cityList 0x1f; ./tt key cityList 0x0a; sleep 1; Dt set; but set; ./tt win rvrt; sleep 1; Dt Revert; sel Revert; but "after Revert"
echo "== R3 set a zone, collapse all regions, Revert (want the old zone, selected)"; start; Dt old; sel old; ./tt key cityList 0x1f; ./tt key cityList 0x1f; ./tt key cityList 0x0a; sleep 1; Dt set; ./tt key cityList 0x1c 0x1c 0x1c 0x1c; sleep 1; sel collapsed; ./tt win rvrt; sleep 1; Dt Revert; sel Revert; shot r3
echo "== H1 started with local, local again, then GMT (want both false)"; mode localTime; start; mode localTime; st "local (want true)"; mode greenwichMeanTime; st GMT
echo "== H0 started with GMT, then local (want both true)"; start; mode localTime; st local; mode greenwichMeanTime
echo "== H2 GMT twice, then local (want both true)"; start; mode greenwichMeanTime; mode greenwichMeanTime; st "GMT (want false)"; mode localTime; st local
echo "== H3 start GMT, local, Revert, local (want false, then true)"; mode greenwichMeanTime; start; mode localTime; ./tt win rvrt; sleep 1; st Revert; mode localTime; st local
echo "== H4 start local, GMT, Revert, GMT (want true, then false)"; start; mode greenwichMeanTime; ./tt win rvrt; sleep 1; st Revert; mode greenwichMeanTime; st GMT
echo "== far zone: start must show it"; start; ./tt key cityList 0x04; sleep 1; ./tt key cityList 0x1d; sleep 1; ./tt key cityList 0x04; sleep 1; ./tt key cityList 0x0a; sleep 1; Dt far; start; sel far; shot far
quitit; echo "##### end $1"
