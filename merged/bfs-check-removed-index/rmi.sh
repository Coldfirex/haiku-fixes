#!/bin/sh
# rmi.sh <label> [trials]: an index that is removed while a live query still
# holds it, and checkfs (see rmi.c, which must be in the same folder).
# Run as root. Uses only an image in /boot/home/rmi, mounted at
# /boot/home/rmi/mnt.
# Modes: held     the query uses the removed index
#        stale    the same, and a file is deleted after rmindex
#        noquery  control: no query at all
#        other    control: the query uses another index, which stays
# KINDS="str i32" limits the index types.
# DEL=1 also deletes a file after the repair, and looks for lost blocks. On a
# kernel without the fix, this leaves a dangling pointer in the kernel until the
# image is unmounted: only do it on a virtual machine with a snapshot.
# On a 32-bit hybrid, run it as: CC="setarch x86 gcc" sh rmi.sh ...
L=${1:-nolabel}; N=${2:-3}; CC=${CC:-gcc}; DEL=${DEL:-0}
KINDS=${KINDS:-"str i32 i64 flt dbl size"}
HERE=$(cd "$(dirname "$0")" && pwd)
D=/boot/home/rmi; M=$D/mnt; I=$D/img; LOG=/var/log/syslog
MOUNTED=0; HP=; BUGS=0; CTL=0; BAD=0; GOOD=0
mkdir -p $D $M || exit 1

release() { # ends our query process
	[ -n "$HP" ] || return 0
	kill $HP 2>/dev/null; wait $HP 2>/dev/null; HP=; sleep 1
}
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
finish() {
	trap - 0 1 2 15; release; um && rm -f $I; echo "RMI-END $L"; exit $1
}
trap 'finish 1' 0 1 2 15

fresh() { # a new volume with indices and files
	release; um || finish 1
	rm -f $I; dd if=/dev/zero of=$I bs=1M count=128 2>/dev/null
	mkfs -t bfs -q -o "block_size 2048" $I rmitest >/dev/null 2>&1 \
		|| { echo "MKFS FAILED"; finish 1; }
	mount -t bfs $I $M || { echo "MOUNT FAILED"; finish 1; }
	MOUNTED=1
	mkindex -d $M -t string rmi_str; mkindex -d $M -t int rmi_i32
	mkindex -d $M -t llong rmi_i64; mkindex -d $M -t float rmi_flt
	mkindex -d $M -t double rmi_dbl; mkindex -d $M -t string rmi_oth
	$D/rmi make $M || { echo "MAKE FAILED"; finish 1; }
	sync; sleep 1
}

snap() { # <name>: files and inode names as they are now
	$D/rmi sum $M 2>&1 | sort > $D/sum.$1
	$D/rmi names $M 2>&1 | sort > $D/names.$1
}


judge() { # <text> <ok|wrong|invalid>
	case $2 in
	ok) v=CORRECT; GOOD=$((GOOD + 1));;
	invalid) v=INVALID; BAD=$((BAD + 1));;
	*)
		v=WRONG
		case $MODE in
		held|stale) BUGS=$((BUGS + 1));;
		*) CTL=$((CTL + 1));;
		esac;;
	esac
	echo "RESULT $L trial $t $KIND $MODE $1: $v"
}

cf() { # <step> [-c]: runs checkfs, prints all of its output, and judges it
	echo "  -- $1: checkfs $2"
	l0=$(wc -l < $LOG)
	checkfs $2 $M > $D/cf.out 2>&1; rc=$?
	tr '\r' '\n' < $D/cf.out | sed 's/^/  | /'
	echo "  -- $1: exit status $rc"
	sleep 1; l1=$(wc -l < $LOG)
	if [ $l1 -ge $l0 ]; then
		tail -n +$((l0 + 1)) $LOG | tr -cd '\11\12\40-\176' \
			| grep "bfs: " | sed 's/^/  syslog| /'
	else
		echo "  syslog was rotated"
	fi
	wt=$(grep -c "has wrong type" $D/cf.out)
	nd=$(grep -c "names don't match" $D/cf.out)
	inc=$(grep -c "could not be" $D/cf.out)
	as=$(sed -n 's/^[^0-9]*\([0-9][0-9]*\) blocks already set.*/\1/p' $D/cf.out)
	na=$(sed -n 's/^[^0-9]*\([0-9][0-9]*\) blocks not allocated.*/\1/p' \
		$D/cf.out)
	fr=$(sed -n 's/^[^0-9]*\([0-9][0-9]*\) blocks could be freed.*/\1/p' \
		$D/cf.out)
	r=wrong
	if [ -z "$as" ] || [ -z "$na" ] || [ -z "$fr" ]; then r=invalid
	elif [ "$rc $wt $nd $inc $as $na $fr" = "0 0 0 0 0 0 0" ]; then r=ok; fi
	judge "$1 (exit $rc, wrong type $wt, wrong names $nd, incomplete $inc,\
 already set $as, not allocated $na, could be freed $fr)" $r
}

same() { # <step> <sum|names> <snapshot>: compares it with "before"
	r=ok
	if [ ! -s $D/$2.before ]; then r=invalid
	elif ! diff $D/$2.before $D/$2.$3 > $D/diff.out 2>&1; then
		r=wrong; sed 's/^/  diff| /' $D/diff.out
	fi
	judge "$1" $r
}

setup() { # volume, query and rmindex for $KIND and $MODE
	echo "--- trial $t $KIND $MODE"
	fresh
	idx=rmi_$KIND; [ $KIND = size ] && idx=size
	q="$idx>0"; [ $KIND = str ] && q="$idx=*"
	[ $MODE = other ] && q="rmi_oth=*"
	if [ $MODE != noquery ]; then
		rm -f $D/ready
		$D/rmi hold $M "$q" $D/ready & HP=$!
		w=0; while [ ! -s $D/ready ] && [ $w -lt 20 ]; do
			sleep 1; w=$((w + 1)); done
		got=$(cat $D/ready 2>/dev/null)
		echo "  query \"$q\", process $HP, read ${got:-no} entries"
	fi
	rmindex -d $M $idx; rrc=$?
	echo "  rmindex $idx: exit status $rrc"
	bad=
	[ $rrc = 0 ] || bad="rmindex failed"
	lsindex $M 2>/dev/null | grep -q "^$idx\$" && bad="the index is still there"
	if [ $MODE != noquery ]; then
		kill -0 $HP 2>/dev/null || bad="the query process has gone"
		[ "${got:-0}" -ge 1 ] || bad="the query read nothing"
	fi
	if [ $MODE = stale ]; then rm $M/f10; fi
	sync; sleep 1
	if [ -n "$bad" ]; then judge "setup ($bad)" invalid; return 1; fi
	snap before
	return 0
}

echo "=== $L: kernel $(cat /boot/system/kernel_* | md5sum | cut -c1-8)" \
	"bfs $(md5sum < /boot/system/add-ons/kernel/file_systems/bfs | cut -c1-8)"
[ "$(id -u)" = 0 ] || { echo "MUST RUN AS ROOT"; finish 1; }
$CC -O2 -Wall -o $D/rmi "$HERE/rmi.c" || { echo "TEST BUILD FAILED"; finish 1; }

t=0; KIND=none; MODE=new; fresh; cf "new volume" -c

while [ $t -lt $N ]; do
	t=$((t + 1))
	for KIND in $KINDS; do
	for MODE in held stale noquery other; do
		setup || continue
		cf "check only" -c
		snap check
		same "files after the check" sum check
		same "names after the check" names check
		cf "repair"
		snap repair
		same "files after the repair" sum repair
		same "names after the repair" names repair
		release; sync; sleep 1
		cf "query closed" -c
		snap closed
		same "files, query closed" sum closed
		if [ $DEL = 1 ] && [ $MODE != stale ]; then
			# nothing else may be deleted before the unmount
			rm $M/f1; sync; sleep 1
			um || finish 1
			mount -t bfs $I $M || { echo "MOUNT FAILED"; finish 1; }
			MOUNTED=1
			cf "f1 deleted, mounted again" -c
		fi
	done; done

	# a repair that is stopped after it has been through the index:
	# 1 call for the index, 10 for the files in it
	KIND=str
	for MODE in held noquery; do
		setup || continue
		$D/rmi part $M 11 > $D/part.out 2>&1; prc=$?
		sed "s/^/  | /" $D/part.out
		if [ $prc != 0 ]; then
			judge "interrupted repair" invalid; continue
		fi
		snap part
		same "files after an interrupted repair" sum part
		same "names after an interrupted repair" names part
		release
		cf "repair after an interrupted repair"
		snap end
		same "files at the end" sum end
		same "names at the end" names end
	done
done

echo "SUMMARY $L: correct $GOOD, wrong with a held index $BUGS," \
	"wrong controls $CTL, invalid $BAD"
finish 0
