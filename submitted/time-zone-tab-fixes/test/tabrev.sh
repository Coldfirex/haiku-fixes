cd /boot/home/ta; q(){ hey Time quit >/dev/null 2>&1; sleep 2; }; Z(){ echo "   $1 $(strings -n 2 "/boot/home/config/settings/Time settings" | tail -1) $(date +%z)"; }
for n in fix combo; do q; (./$n/Time >app.log 2>&1 &); sleep 4; ./tt key tabView 0x1d 0x20; sleep 1; ./tt set greenwichMeanTime 1; ./tt win _rtc; sleep 1; q
(./$n/Time >app.log 2>&1 &); sleep 4; ./tt key tabView 0x1d 0x20; sleep 1; echo "$n"; Z old; ./tt get cityList Selection
./tt key cityList 0x1f; ./tt key cityList 0x1f; ./tt key cityList 0x0a; sleep 1; Z set; ./tt key tabView 0x1d 0x20; sleep 1; ./tt get revert Enabled; ./tt win rvrt; sleep 1; Z "Revert from Network tab"; ./tt key tabView 0x1c 0x20; sleep 1; ./tt get cityList Selection; done; q
