# BFS: deadlock between bfs_io() and a write to the same file (finding Z)

Seen 2026-12-15, VM 109 (x86 gcc2, nightly kernel hrev60072+2732, bfs = test
merge bfs-all21), cycle 65 of full.sh: a BFS image FILE on the BFS boot
volume, filled by 4 writers, with sync and checkfs. SSH stopped answering, ping
worked, both CPUs idle. None of our branches touches bfs_io() or its hooks;
the function is the same in RenkuOS main, haiku/haiku, air/OS and R5OS. Reproduced
on the unmodified nightly the same day, see below.

Lock 0xdfc51b7c, "bfs inode" (the image file): no holder, 1 active reader,
waiting: 17 (write), 417 (read), 54 (read).
1. bfs_io() takes the inode's read lock and keeps it until the I/O is finished
   (iterative_io_finished_hook()). That is the active reader.
2. Thread 17 "block notifier/writer" writes blocks of the inner volume to the
   file: bfs_write -> Inode::WriteAt -> rw_lock_write_lock: waits.
3. Thread 54 "scsi notifier 2" reports finished I/O of the boot disk. The
   finished request was part of an inner do_iterative_fd_io(), so it starts the
   next part itself: do_iterative_fd_io_iterate -> vfs_vnode_io -> bfs_io ->
   read lock of the same file: waits behind the writer.
4. The request from 1 can only be reported finished by thread 54. (Read from
   the code and the traces; which request holds the lock was not looked up.)
All I/O of the boot disk then waits (bash, registrar in IORequest::Wait()).

Related: finding T (../vfs-iterative-io), where the same nesting overflows the
stack. Both come from starting new file system I/O in the notifier thread.
T's fix does not obviously cover this: it must not call bfs_io() from the
notifier. To do: read T's fix for that, reproduce on stock, then decide on one
fix for both.

How the traces were taken: kdl109.sh, kernel debugger keys through Proxmox,
output read from guest memory (works with the virtio display, without reset).

T's fix read (228860541b): it does NOT cover this. It moves the next iteration
to the call that is still scheduling; here no call is scheduling any more (the
disk is asynchronous), so the notifier thread runs the iteration as before.
Directions for a fix, none chosen: run the iteration on a worker thread when
called from a notifier; or have bfs_io() not wait for the inode lock there.

## Reproduced on the unmodified nightly (2026-12-15)
VM 109 rolled back to hrev60072+2732 (kernel 5106ec28, bfs aa58bc87):
zrepro.sh = full.sh in a loop, 64 MB image file on /boot, 4 KiB blocks. Stopped
answering after 3 cycles. Same picture (kz-waiting.txt, kz-bt.txt): the image
file's "bfs inode" lock has 28 active readers; thread 17 "block
notifier/writer" waits to write, thread 54 "scsi notifier 2" waits to read in
bfs_io(), called from do_iterative_fd_io_iterate().
So an existing bug, triggered in minutes; our 20 BFS fixes have no part in it.

## Fix written (2026-12-15), not compiled or tested yet
Branch vfs-iterative-io-image-file on main 4b0b53685d: T's commit (rebased) plus
one commit. Only image files mounted directly (`mount -t bfs file dir`) are
affected: the volume's fd is then the file itself, and its io() hook is
bfs_io(). A file device (devfs, B_MOUNT_VIRTUAL_DEVICE) has no io() and
transfers synchronously (that is T's case).
For S_ISREG vnodes the call that started the request now waits for each batch
of sub requests and schedules the next; the notifier only wakes it up. Up to 8
extents per request stay asynchronous. Why the wait is safe: the outer
requests are on a device, which the notifier can always continue; with images
in images every level waits in its own caller.
Cost: a request with more than 8 extents blocks its caller (page writer,
read-ahead); to measure.
Checks to do: fork/PR search, both builds, zrepro.sh stock vs fixed, image
in image, failed sub request (the waiting call must wake), filerace/fsync.

Also seen, not fixed: do_synchronous_iterative_vnode_io() (file system without
io(), or no memory) treats B_BUFFER_OVERFLOW from get_vecs (more than 8 vecs)
as an error and does not handle sparse vecs (offset -1). From reading only.

existing-prs (2026-12-15): none. RenkuOS PR search (vfs_request_io,
do_iterative_fd_io, iterative I/O, image file deadlock): no hits. Haiku master,
R5OS main and air/OS master: vfs_request_io.cpp differs from ours only in
VnodeIO (falls back when read/write_pages return B_UNSUPPORTED), so all have
the same deadlock.

## Tested on VM 109, 2026-12-16 (x86 gcc2 hybrid, kernel from c95e3026c6)
imgtest.sh: image file of 16384 separate 4 KiB runs on a BFS scratch disk,
filled by 4 writers, remount, checkfs, shrinkstress with byte check; block
sizes 4096, 1024, 2048. Both with bfs = main + our 20 fixes.
| build | rounds | result |
| without the fix | 14, froze in the 15th | froze; "scsi notifier 1" waits for an inode rwlock |
| with the fix | 180 (60 per block size) | all clean, also image in image |
Time per round 2.3 s without and 2.1 s with the fix: no slowdown seen in
this test. Not done: 64-bit, failing sub requests, throughput of large files.

Found on the way, not ours: mkfs on an image file leaves it registered as a
file disk device (two open descriptors in kernel_team), so a volume with such
a file on it cannot be unmounted ("busy") until `diskimage unregister <file>`.
Same without the fix.

## Tested on VM 108 (x86_64), 2026-12-16 (x86_64-2026-12-16.txt)
Same bfs in both, only the image fix differs (kernels 23c5b927 / c0e13f6e, both
with the two page writer patches).
- Without: froze in round 16, "scsi notifier 1" waits for the inode rwlock that
  sync and the Desktop wait for, too. With: 180 of 180 rounds right, image in
  image right.
- 256 MB image in 65536 pieces, 100 MB each, 5 runs: without 1335-1410 ms write,
  1336-1409 read; with 1390-1732/1489-1845 in one series, 1187-1536/1203-1665 in
  the other. No clear difference, too few runs for a small one.
- stress-ng in the image, 8 loads of 60 s: all rc 0, checkfs clean.
Open: failing sub requests (lapn/w65: test kernel with injected read errors, queued).

## Failing sub requests, VM 108, 2026-12-16 (x86_64-read-errors-2026-12-16.txt)
Test kernel with both commits and injected read errors (einj.pl): every 41st read
sub request of an image file fails, every 97th also cancels the rest of its batch.
60 rounds of 4 parallel reads: 183 right, 57 read errors, 0 wrong data, no hang,
both volumes could be unmounted.
Open: the laptop stopped answering on 2026-12-15 with this fix, about a minute
after the image file was truncated, probably while mounted (laptop-2026-12-15.md).
trunc.sh does that on purpose, with and without the fix (running).

## Truncated while mounted, VM 108, 2026-12-16 (trunc.sh)
With the fix: panic in round 1 at unmount, "acquire_vnode(): node wasn't used!", free_vnode() ->
WriteModified() -> vfs_write_pages() -> bfs_io(). Writing the pages of the cut-off image had failed before.
That is the known bug PR #1361 (open) fixes, not in this code. Control without the fix (kernel 23c5b927, same bfs): the same panic, same stack.
With #1361 (kernel 0e05f102, without the fix; a build mistake made the "with" kernel the same one): no panic, but 3 of 3 runs
hang after 2 to 5 rounds: one writer waits in "pguq" (modified page quota), as the writes behind the cut fail for ever; told
perf-scaling. Not this bug. Repeated with two different kernels and trunc2.sh (too little written for the quota): unmount hangs in all 4 runs, with the fix
(round 4, 4) and without it (round 8, 8), in the block cache: see ../block-cache-failed-write-lock/. So not caused by this fix;
whether it survives 40 rounds is open until that hang is fixed. The laptop's hang of 2026-12-15 is still open.

## Seen again 2026-12-17 (headless-boot's 64-bit soak, VM 108)

joint-bfs-4015b, BFS volume in an image file on /boot, stress-ng revio first. KDL: "scsi notifier 2" (boot disk):
IOSchedulerSimple::_RequestNotifier -> IORequest::NotifyFinished (x3) -> do_iterative_fd_io_iterate -> vfs_vnode_io -> bfs_io ->
rw_lock_read_lock on the image file's "bfs inode" lock: 5 active readers, a queued writer (2530), and the notifier as a new reader
blocked behind the writer, while the readers wait for completions only the notifier delivers. Page writer waits on cvar:page;
639915 modified pages. Same deadlock as above, on x86_64 now. Screens: bfs-new-inode-abort/evidence/v108-soak-bfsio-deadlock-notifier.png (bt 53 + rwlock), v108-soak-page-stats.png, v108-soak-kernel-threads.png (hf a67a6ed).

## Truncated while mounted, 40 rounds, VM 108 (x86_64), 2026-12-18 (x86_64-trunc-2026-12-18.txt)
trunc131.sh (trunc.sh with its paths changed; it unregisters the image files before the final unmount, then runs checkfs -c on the outer
volume). Both builds: main 1bc93cc89c + #1592 (block cache: failed read) + #1493 (bfs double indirect) + perf-scaling's page writer set
(#1593, "do not free a vnode in the I/O notifier", page-writer-failed-writes 5bffbec16e) + quota fix v2 3d05bede18; fix = + 0001/0002.
Kernels fix e039fc43 / ctl 671a6eea, the same bfs 1685edac, md5 proven after each restart; 0 warnings in kernel/fs.
  fix: 40 of 40 rounds, outer volume alive and inner volume unmounted every round; outer unmounted, checkfs -c rc 0, 0/0/0.
  ctl: 40 of 40, the same; checkfs -c rc 0, 0/0/0.
So cutting the image file while mounted no longer hangs with the fix (the laptop hang of 2026-12-15 is not reproduced) and does not
differ from the control. Earlier attempts today hung in both builds alike, and so do not count against the fix: without #1493 (round 1;
frag's image gives "Bad data" in the page writer) and without the page writer set (control after round 2, fix after round 5, one CPU busy).
This test needs those fixes merged before it can run on plain main.
Next: REVIEW.md pass and PR text update (PR.md "waits for trunc.sh" -> done; list the prerequisites for the test, not for the fix).

## Rebase and REVIEW.md, 2026-12-18
Rebased with git replay onto main 76688df9fd: branch vfs-image-io-main 2f6dfc33e1 + 23285dc18d, patch-ids e18b3f011dcb / da1889fdc9e5
identical to the tested c9b266269e + 1dac4c8f59; vfs_request_io.cpp unchanged on main since 4b0b53685d (main gained #1361 in vfs.cpp and a
B_DMA_IO flag in IORequest::LockMemory, neither touches this path). Test base 1bc93cc89c had the same kernel/fs.
REVIEW.md (fetched 2026-12-18): §1.1 Signed-off-by on both commits, §1.2 Assisted-by, §1.4/1.5 summary + testing in PR.md; §2: 1 file, +121/-6
(< 400); no new files (no SPDX needed); §3 class: high-risk path (src/system/kernel/**): 2 approvals, real hardware + stress + revert plan.
Revert plan: yes. Stress: yes (VMs, both archs, error injection, truncation). Real hardware: laptop run t132 (below) - was the gap.
§9: (1) error paths: one cookie reference per iterate call, put on every return; finish puts the request's reference; (2) sleeping: the
caller waits on a ConditionVariable only for regular-file vnodes, entry added before the state check (no lost wakeup); the notifier no
longer calls into a file system; (4) lifetimes: cookie outlives finish while a caller holds a reference; ConditionVariable is not published;
(6) request_end is off_t; (8) no ABI change. Behaviour change stated in the PR: for image files the caller of an asynchronous request of more
than 8 vecs now waits for it. Searches (RenkuOS PRs/main, Haiku, AirOS, R5OS) as on 2026-12-15, repeated for main 76688df9fd: no change.

## Real hardware: laptop (x86_64, USB Seagate disk), 2026-12-18 (t132)
Fix kernel e039fc43 + bfs 1685edac (the VM 108 run-3 build: main 1bc93cc89c + #1592 + #1493 + page writer set + quota v2 + 0001/0002),
md5 proven after the restart.
- trunc132.sh (trunc.sh on /dev/disk/usb/0/0/raw), 40 rounds: all 40 go on, inner volume unmounted every round, outer unmounted,
  checkfs -c rc 0, 0/0/0 (laptop-trunc-2026-12-18.txt).
- imgtest.sh (16384-piece image on the USB disk, 10 cycles x 3 block sizes + image in image): no hang, all checkfs 0/0/0 except one
  "1 could be freed" before a remount (bs 1024 cycle 2; the abort-group-counters bug, not in this bfs), outer checkfs rc 0.
  shrinkstress verify found bad bytes in 9 of 33 runs (laptop-imgtest-2026-12-18.txt).
- Control for the bad bytes, direct132.sh: the same shrinkstress seeds straight on the USB disk, no image file, STOCK kernel d4292f36
  and stock bfs e4be21fa: the same cycles fail with the same first bad offsets (352256, 569344, 49152, 188416, 32768, 194560, 817152)
  (laptop-direct-stock-2026-12-18.txt). So the bad bytes are a stock BFS bug, deterministic per seed, independent of the image path.
  Matches the symptom of my open #1492 (bfs_get_file_map maps past the last block; data lost after remount, checkfs clean).
  The VM runs of 2026-12-16 had #1492 in their "20 fixes" bfs. Confirmed on the laptop (t134): main 7/30 bad, main + #1492 0/30 (../file-map-unaligned/STATUS.md).
Result for this fix: real hardware done; no hang, no new error; the laptop hang of 2026-12-15 not reproduced.
2026-12-18 OPENED as RenkuOS/Source#1666 (all tests incl. laptop, REVIEW.md done).
