# tt303.sh <label>: byte-range lock tests: lockcases (unlock all/end/start/middle), getlkrd (F_GETLK read vs read),
# then stress-ng --fcntl/--lockf/--flock 2 each for 60 s with --verify, in ~/b303/t on /boot.
L=$1; B=$(dirname $0); O=$B/res303-$L; rm -rf $O; mkdir -p $O/t; exec > $O/out.txt 2>&1; cd $O/t
echo "kernel $(md5sum < $(ls /boot/system/kernel_x86* | head -1) | cut -c1-8)"
$B/lockcases; $B/getlkrd
stress-ng --fcntl 2 --lockf 2 --flock 2 -t 60s --verify --temp-path $O/t > sng.txt 2>&1; echo "stress-ng exit $?"
grep -ai 'passed\|failed:\|fail:\|error' sng.txt | head -8
echo "syslog PANIC/ASSERT: $(grep -ac 'PANIC\|ASSERT' /var/log/syslog)"; cd /; rm -rf $O/t; echo TT303END
