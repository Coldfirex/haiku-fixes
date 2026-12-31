#!/bin/sh
# matrix.sh: exit status of UnitTester without (base) and with (fix) the change
export LIBRARY_PATH="%A/lib:/boot/home/config/non-packaged/lib:/boot/home/config/lib:/boot/system/non-packaged/lib:/boot/system/lib"
mkdir -p ~/config/settings/system/debug_server; echo "default_action kill" > ~/config/settings/system/debug_server/settings
cd ~/ut
t() { # label args...
	l="$1"; shift
	( cd w; timeout 60 ./UnitTester "$@" ) > out.txt 2>&1 < /dev/null; r=$?
	echo "[$v] $l: rc=$r  suites=$(grep -c 'probe getTestSuite called' out.txt)  $(grep -E 'ERROR|load_add_on|No tests|not a valid|nvalid|OK|FAIL|Failures' out.txt | tr '\n' '|' | cut -c1-260)"
}
set_up() { rm -rf w; mkdir -p w/lib; cp $v/UnitTester w/; cp $v/lib/libcppunit.so w/lib/; }
for v in base fix; do
	[ -f $v/UnitTester ] || { echo "$v missing"; continue; }
	echo "== $v libcppunit $(md5sum < $v/lib/libcppunit.so)"
	set_up; t "no tests"
	cp probe-pass-$v.so w/lib/probe.so; t "all pass"; t "named pass" Probe::Pass; t "unknown name" Nope::Nope; t "--list" --list; t "--help" --help
	echo junk > w/lib/zzz_broken.so; t "pass + broken last"; t "named pass + broken" Probe::Pass
	set_up; echo junk > w/lib/aaa_broken.so; cp probe-pass-$v.so w/lib/probe.so; t "broken first + pass"; ls -U w/lib | tr '\n' ' '; echo
	set_up; cp probe-fail-$v.so w/lib/probe.so; t "one fails"; t "named fail" Probe::Fail; t "named pass of two" Probe::Pass
	if [ -f $v/lib/libsharedtest.so ]; then set_up; cp $v/lib/libs*test.so w/lib/; t "real suites list" --list; tail -3 out.txt; fi
done
echo MATRIX-END
