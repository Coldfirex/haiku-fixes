#!/bin/sh
# crm.sh <label> [trials] [race trials]: deleted, still open nodes that are
# closed while checkfs runs (see crm.c). Uses only an image in /boot/home/crm,
# mounted at /boot/home/crm/mnt. crm.c must be in the same folder as this.
# THR (us) is how long a change must wait before the race test closes files.
# On a 32-bit hybrid, run it as: CC="setarch x86 gcc" sh crm.sh ...
L=${1:-nolabel}; N=${2:-3}; R=${3:-5}; THR=${THR:-2000}; CC=${CC:-gcc}
HERE=$(cd "$(dirname "$0")" && pwd)
D=/boot/home/crm; M=$D/mnt; I=$D/img; MOUNTED=0; BUGS=0; BAD=0; CTL=0
mkdir -p $D $M || exit 1

um() {
	[ $MOUNTED = 1 ] || return 0
	for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
		if unmount $M 2>/dev/null; then
			MOUNTED=0; diskimage unregister $I >/dev/null 2>&1; return 0
		fi
		sleep 1
	done
	echo "UNMOUNT FAILED $M"; return 1
}
finish() { trap - 0; um && rm -f $I; echo "CRM-END $L"; exit $1; }
trap 'finish 1' 0 1 2 15

fresh() { # a new volume with some files
	um || finish 1
	rm -f $I; dd if=/dev/zero of=$I bs=1M count=256 2>/dev/null
	mkfs -t bfs -q -o "block_size 2048" $I crmtest >/dev/null 2>&1 \
		|| { echo "MKFS FAILED"; finish 1; }
	mount -t bfs $I $M || { echo "MOUNT FAILED"; finish 1; }
	MOUNTED=1
	mkdir $M/d; for i in 1 2 3 4 5 6 7 8 9 10; do
		dd if=/dev/urandom of=$M/d/f$i bs=1k count=100 2>/dev/null; done
	sync
}

cf() { # <text> [-c]: runs checkfs, prints all of its output, sets FREED
	echo "  -- $1: checkfs $2"
	checkfs $2 $M > $D/cf.out 2>&1; rc=$?
	tr '\r' '\n' < $D/cf.out | sed 's/^/  | /'
	echo "  -- $1: exit status $rc"
	FREED=$(sed -n 's/^[^0-9]*\([0-9][0-9]*\) blocks could be freed.*/\1/p' \
		$D/cf.out)
	if [ $rc != 0 ] || [ -z "$FREED" ]; then FREED=invalid; fi
}

verdict() { # <name> <in the check> <after it> <control: yes|no>
	if [ "$BASE" != 0 ] || [ -z "$2" ] || [ "$2" = invalid ] \
		|| [ "$3" = invalid ]; then
		v="INVALID"; BAD=$((BAD + 1))
	elif [ "$2" = 0 ] && [ "$3" = 0 ]; then v="CORRECT"
	else
		v="WRONG"
		if [ "$4" = yes ]; then CTL=$((CTL + 1)); else BUGS=$((BUGS + 1)); fi
	fi
	echo "RESULT $L $1: before $BASE, in the check $2, left after it $3: $v"
}

echo "=== $L: kernel $(cat /boot/system/kernel_* | md5sum | cut -c1-8)" \
	"bfs $(md5sum < /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8)"
$CC -O2 -Wall -o $D/crm "$HERE/crm.c" || { echo "TEST BUILD FAILED"; finish 1; }

t=0
while [ $t -lt $N ]; do
	t=$((t + 1))
	for kind in file attr dir attrdir; do
	for mode in check repair; do
	for when in before after during; do
		n="trial $t $kind closed-$when $mode"; echo "--- $n"
		fresh; cf "new volume" -c; BASE=$FREED
		$D/crm step $M $kind 20 $when $mode > $D/step.out 2>&1; rc=$?
		sed 's/^/  | /' $D/step.out; echo "  -- crm exit status $rc"
		S=$(sed -n 's/^STEP.*could be freed \([0-9]*\), status complete$/\1/p' \
			$D/step.out)
		grep -q "used blocks too low" $D/step.out && S=too-low
		sleep 2; sync
		cf "after the test" -c; A=$FREED
		c=yes; [ $when = during ] && c=no
		verdict "$n" "$S" "$A" $c
		if [ "$A" != 0 ]; then
			cf "second repair"; cf "after the second repair" -c
			echo "  left after the second repair: $FREED"
		fi
	done; done; done
done

t=0
while [ $t -lt $R ]; do
	t=$((t + 1)); n="trial $t real-checkfs race repair"; echo "--- $n"
	fresh; cf "new volume" -c; BASE=$FREED
	$D/crm race $M 6000 200 $THR repair > $D/step.out 2>&1; rc=$?
	tr '\r' '\n' < $D/step.out | sed 's/^/  | /'; echo "  -- crm exit status $rc"
	S=$(sed -n 's/^[^0-9]*\([0-9][0-9]*\) blocks could be freed.*/\1/p' \
		$D/step.out)
	[ $rc = 0 ] || S=invalid
	sleep 3; sync
	cf "after the test" -c; verdict "$n" "$S" "$FREED" no
done

echo "SUMMARY $L: wrong results with files closed during the check: $BUGS," \
	"wrong controls: $CTL, invalid: $BAD"
echo "(a CORRECT race trial can also mean that the window was missed)"
finish 0
