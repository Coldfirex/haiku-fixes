#!/bin/bash
# fstest-remote.sh [iso9660] [udf] [ntfs]   (default: all three)
#
# Tests what the file systems do when file_cache_create() or file_map_create()
# returns NULL. Needs a kernel with test-fail-cache.diff. Everything is in
# /boot/home/fstest: only image files there are formatted and mounted.
#
# Every step prints "RUN  ..." before it starts and then PASS or FAIL. The log
# is synced each time, so after a crash the last RUN line names the step. No
# FSTEST-END line means that the script did not finish.

export LC_ALL=C
mkdir -p /boot/home/fstest/mnt /boot/home/fstest/src || exit 1
cd /boot/home/fstest || exit 1

FC=/boot/home/fstest/failcache
MNT=/boot/home/fstest/mnt
LOG=/boot/home/fstest/fstest.log
FILES="a.bin b.bin c.bin"
PASSED=0
FAILED=0

: > "$LOG"

say() { echo "$*" | tee -a "$LOG"; sync; }
pass() { PASSED=$((PASSED + 1)); say "PASS $*"; }
fail() { FAILED=$((FAILED + 1)); say "FAIL $*"; }
finish() { say "passed $PASSED failed $FAILED"; say "FSTEST-END"; exit $((FAILED != 0)); }

# step NAME WANT MODE OPERATION PATH [PATH2]: one operation with failcache
step() {
	local name="$1" want="$2" got
	shift 2
	say "RUN  $name"
	got=$("$FC" "$@" 2>&1)
	if [ "$got" = "$want" ]; then
		pass "$name: $got"
	else
		fail "$name: got '$got', want '$want'"
	fi
}

# same NAME GOT WANT: compares two values
same() {
	if [ "$2" = "$3" ]; then
		pass "$1"
	else
		fail "$1: got '$(echo "$2" | tr '\n' ' ')', want '$(echo "$3" | tr '\n' ' ')'"
	fi
}

# sums DIR: checksums of the three files
sums() { (cd "$1" && md5sum $FILES) 2>&1; }

mounted() { [ "$(stat -c %d "$MNT")" != "$(stat -c %d /boot/home/fstest)" ]; }

# domount NAME TYPE DEVICE [-ro]
domount() {
	local name="$1" type="$2" device="$3" flag="$4"
	say "RUN  $name"
	# $flag is empty or -ro
	if mount -t "$type" $flag "$device" "$MNT" >> "$LOG" 2>&1 && mounted; then
		pass "$name"
		return 0
	fi
	fail "$name"
	return 1
}

# dounmount NAME: another program may look at a new volume for a moment
dounmount() {
	local name="$1" i
	say "RUN  $name"
	for i in 1 2 3 4 5; do
		if unmount "$MNT" >> "$LOG" 2>&1; then
			pass "$name"
			return 0
		fi
		sleep 2
	done
	fail "$name (still busy)"
	return 1
}

# Every number is different, so a wrong or moved block changes the checksum.
make_files() {
	seq 100000 199999 2>/dev/null | head -c 200000 > "$1/a.bin"
	seq 500000 599999 2>/dev/null | head -c 70000 > "$1/b.bin"
	seq 900000 999999 2>/dev/null | head -c 5000 > "$1/c.bin"
}

# test_readonly NAME TYPE IMAGE MODE...
test_readonly() {
	local fs="$1" type="$2" image="$3" mode
	shift 3

	domount "$fs: mount" "$type" "$image" -ro || return
	say "RUN  $fs: off: read all files"
	same "$fs: off: checksums" "$(sums "$MNT")" "$WANT"
	step "$fs: cache: a file already in memory still works" OK \
		cache read "$MNT/a.bin"
	dounmount "$fs: unmount" || return

	for mode in "$@"; do
		# A new mount: no file is in memory, so each open has to load it.
		domount "$fs: $mode: mount" "$type" "$image" -ro || return
		step "$fs: $mode: open fails" ENOMEM "$mode" open "$MNT/a.bin"
		step "$fs: $mode: open and read fails" ENOMEM "$mode" read "$MNT/b.bin"
		step "$fs: $mode: stat fails" ENOMEM "$mode" stat "$MNT/c.bin"
		step "$fs: $mode: fails again" ENOMEM "$mode" read "$MNT/a.bin"
		step "$fs: $mode: missing file is still ENOENT" ENOENT \
			"$mode" open "$MNT/missing"
		say "RUN  $fs: $mode: off again: read all files"
		same "$fs: $mode: off again: checksums" "$(sums "$MNT")" "$WANT"
		dounmount "$fs: $mode: unmount" || return
	done
}

make_iso() {	# make_iso IMAGE [OPTION]
	if command -v mkisofs > /dev/null; then
		mkisofs -quiet -R $2 -V FSTEST -o "$1" src >> "$LOG" 2>&1
	else
		say "no mkisofs, using an existing $1"
	fi
	[ -s "$1" ]
}

test_iso9660() {
	say "RUN  iso9660: image"
	if make_iso iso.img; then
		pass "iso9660: image"
	else
		fail "iso9660: image"
		return
	fi
	test_readonly iso9660 iso9660 /boot/home/fstest/iso.img cache
}

test_udf() {
	say "RUN  udf: image"
	if make_iso udf.img -udf; then
		pass "udf: image"
	else
		fail "udf: image"
		return
	fi
	test_readonly udf udf /boot/home/fstest/udf.img cache map
}

listing() { ls -A "$MNT/t" 2>&1 | sort; }

test_ntfs() {
	local device

	say "RUN  ntfs: image"
	# left over from a run that was stopped
	[ -e /boot/home/fstest/ntfs.img ] \
		&& diskimage unregister /boot/home/fstest/ntfs.img >> "$LOG" 2>&1
	rm -f /boot/home/fstest/ntfs.img
	dd if=/dev/zero of=/boot/home/fstest/ntfs.img bs=1M count=64 2>> "$LOG"
	device=$(diskimage register /boot/home/fstest/ntfs.img 2>&1 \
		| grep -oE '/dev/disk/virtual/files/[0-9]+/raw' | head -n 1)
	if [ -z "$device" ]; then
		fail "ntfs: image: no file device"
		return
	fi
	# $device can only be a file device, see the pattern above
	if ! mkfs -q -t ntfs "$device" fstest >> "$LOG" 2>&1; then
		fail "ntfs: image: mkfs"
		diskimage unregister "$device" >> "$LOG" 2>&1
		return
	fi
	pass "ntfs: image"

	ntfs_steps "$device"

	mounted || diskimage unregister "$device" >> "$LOG" 2>&1
}

ntfs_steps() {
	local device="$1" i bad names all

	domount "ntfs: mount" ntfs "$device" || return
	say "RUN  ntfs: off: write and read three files"
	# Own directory: Tracker may create files in the root directory.
	mkdir "$MNT/t" && make_files "$MNT/t"
	same "ntfs: off: checksums" "$(sums "$MNT/t")" "$WANT"
	dounmount "ntfs: unmount" || return

	names=$(printf 'a.bin\nb.bin\nc.bin')

	# Existing files that are not in memory. With O_CREAT, the VFS takes the
	# failed lookup for a missing file, and ntfs then finds that it exists.
	domount "ntfs: mount 2" ntfs "$device" || return
	step "ntfs: cache: open fails" ENOMEM cache open "$MNT/t/a.bin"
	step "ntfs: cache: read fails" ENOMEM cache read "$MNT/t/b.bin"
	step "ntfs: cache: open with O_CREAT fails" EEXIST \
		cache opencreate "$MNT/t/c.bin"
	step "ntfs: cache: link to a file not in memory" ENOMEM \
		cache link "$MNT/t/a.bin" "$MNT/t/hard"
	same "ntfs: listing unchanged" "$(listing)" "$names"
	say "RUN  ntfs: off again: read all files"
	same "ntfs: off again: checksums" "$(sums "$MNT/t")" "$WANT"
	step "ntfs: cache: a file already in memory still works" OK \
		cache read "$MNT/t/a.bin"

	# new file
	step "ntfs: cache: create fails" ENOMEM cache create "$MNT/t/new.bin"
	same "ntfs: listing after failed create" "$(listing)" "$names"
	step "ntfs: off: the new file is absent" ENOENT off stat "$MNT/t/new.bin"
	step "ntfs: off: create works" OK off create "$MNT/t/new.bin"
	step "ntfs: off: create again is EEXIST" EEXIST \
		off create "$MNT/t/new.bin"
	say "RUN  ntfs: write and read the new file"
	cat src/a.bin > "$MNT/t/new.bin"
	same "ntfs: content of the new file" \
		"$(md5sum < "$MNT/t/new.bin")" "$(md5sum < src/a.bin)"
	names=$(printf 'a.bin\nb.bin\nc.bin\nnew.bin')

	# many times: a leaked node or directory entry adds up
	say "RUN  ntfs: cache: 200 failed creates"
	bad=0
	for i in $(seq 1 200); do
		[ "$("$FC" cache create "$MNT/t/many$i")" = ENOMEM ] || bad=$((bad + 1))
	done
	same "ntfs: cache: 200 failed creates (wrong results)" "$bad" 0
	same "ntfs: listing after 200 failed creates" "$(listing)" "$names"

	# A directory has no file cache, so creating one has to work.
	step "ntfs: cache: mkdir works" OK cache mkdir "$MNT/t/dir"
	step "ntfs: cache: create in the new directory fails" ENOMEM \
		cache create "$MNT/t/dir/x"
	step "ntfs: off: that file is absent" ENOENT off stat "$MNT/t/dir/x"
	step "ntfs: off: create in the new directory works" OK \
		off create "$MNT/t/dir/x"

	# ntfs has no hook for these two; they must not leave anything behind.
	step "ntfs: cache: symlink" UNSUPPORTED cache symlink "$MNT/t/sym"
	step "ntfs: off: symlink" UNSUPPORTED off symlink "$MNT/t/sym"
	step "ntfs: cache: link" EROFS cache link "$MNT/t/a.bin" "$MNT/t/hard"
	step "ntfs: off: link" EROFS off link "$MNT/t/a.bin" "$MNT/t/hard"

	say "RUN  ntfs: list and read everything"
	all=$(printf 'a.bin\nb.bin\nc.bin\ndir\nnew.bin')
	same "ntfs: listing at the end" "$(listing)" "$all"
	same "ntfs: checksums at the end" "$(sums "$MNT/t")" "$WANT"
	dounmount "ntfs: unmount 2" || return

	# the same from the disk
	domount "ntfs: mount 3" ntfs "$device" || return
	say "RUN  ntfs: list and read everything after a new mount"
	same "ntfs: listing after a new mount" "$(listing)" "$all"
	same "ntfs: checksums after a new mount" "$(sums "$MNT/t")" "$WANT"
	same "ntfs: new file after a new mount" \
		"$(md5sum < "$MNT/t/new.bin")" "$(md5sum < src/a.bin)"
	dounmount "ntfs: unmount 3"
}


if mounted && ! unmount "$MNT"; then
	fail "setup: a volume from an earlier run is still mounted"
	finish
fi
if [ ! -x "$FC" ] && ! gcc -Wall -o "$FC" failcache.c >> "$LOG" 2>&1; then
	fail "setup: failcache could not be built"
	finish
fi

make_files src
WANT=$(sums src)
say "$WANT"

# This only checks the tool. If the kernel does not have the switch, the first
# "open fails" step of each file system gets OK instead of ENOMEM.
step "setup: failcache works" OK off read /boot/home/fstest/src/a.bin

for fs in ${*:-iso9660 udf ntfs}; do
	case "$fs" in
		iso9660)	test_iso9660 ;;
		udf)		test_udf ;;
		ntfs)		test_ntfs ;;
		*)			fail "unknown file system $fs" ;;
	esac
	if mounted; then
		fail "$fs: volume is still mounted, stopping"
		break
	fi
done
finish
