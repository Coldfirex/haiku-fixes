# I/O notifier thread frees a deleted file, and deadlocks on the BFS journal

Status: cause proven 2026-12-15 (perf-scaling); fix written (branch
vfs-notifier-vnode-free on main 4641666a1f, patch here). Builds on x86_64 and
x86_gcc2; one short soak each passed (2 x 240 s, two disks, no hang or panic).
That does not prove the fix: the deadlock is rare (1 hang in 4 runs). Not submitted.

## What happened
VM 108 (x86_64, main 4641666a1f + page-writer-unwritable-rest, kernel
64fa6bcf), third run of the two-disk test (stress-ng revio 1 + filerace 2 and
file copies on each disk; the 4 GiB scratch disk was full). All writes to the
scratch disk stopped for good; /boot kept working. Kernel debugger output:
kdl-session.txt.

1. Thread 848 (stress-ng) holds "bfs journal" (holder shown by `mutex`). It is
   in Inode::WriteAt() for a write that grows the file, and waits in
   file_cache_write() -> ModifiedPageQueue::WaitIfOverQuota().
2. Thread 50 "scsi notifier 1" waits for the same lock:
   IOSchedulerSimple::_RequestNotifier -> IORequest::NotifyFinished ->
   do_iterative_fd_io_finish -> bfs iterative_io_finished_hook -> put_vnode
   -> free_vnode -> bfs_remove_vnode -> Transaction::Start -> Journal::Lock.
3. The page writer of the disk, fsync() and sync wait for requests whose
   children are finished ("No error"), but only thread 50 can report that.

So the queue can never shrink. 14 more stress-ng threads and the vnode
undertaker wait for the journal, too.

## Cause
bfs_io() takes a reference to the vnode, and the finished hook puts it. If the
file was deleted meanwhile, that is the last one. put_vnode() passes
reenter = true, so dec_vnode_ref_count() frees the vnode in the calling thread
instead of leaving it to the vnode undertaker.

Not caused by page-writer-unwritable-rest. Not the same as finding Z
(fuzz/bfs/image-io-deadlock: inode lock, next iteration started in the
notifier), but the same rule is broken: the notifier must not wait for a lock
whose holder may wait for I/O.

## Other systems
Read 2026-12-15: Haiku master, air/OS master and R5OS main have the same hook
and the same dec_vnode_ref_count(). btrfs, exfat, fat, iso9660 and udf have a
finished hook as well; whether each puts a vnode: to check.
RenkuOS PR search (iterative_io_finished_hook, put_vnode deadlock, notifier
deadlock journal, vnode undertaker): only #1311 and #1361 (both ours), neither
changes this.

## Fix
New put_vnode_async() (fs_interface.h, vfs.cpp): like put_vnode(), but the
vnode undertaker frees the node. Used in the finished hooks of bfs, exfat and
fat, the three that put a vnode (btrfs only unlocks; iso9660 and udf do
nothing). fs_shell maps it to fssh_put_vnode(); userlandfs forwards to
put_vnode(). put_vnode() itself is unchanged: bc46fb3e9a says immediate
freeing is needed for unmount.

Agreed with nvmm-audit: vfs_request_io.cpp stays with their image-io-deadlock
fix; this one changes vfs.cpp and the hooks.

## To do
- Build the 32-bit fs_shell tools and userlandfs server (kernel and file
  systems build on both; on x86_64 those two as well).
- Undertaker blocked on the journal: read, it waits like any other thread, and
  finished I/O no longer depends on it. Confirm in the soak.
- Unmount right after deleting a file under write: the queued node is busy, so
  unmount can return B_BUSY. Compare with and without the fix.
- Reproduce on main (1 hang in 4 runs so far), then soak with the fix, both
  architectures; FAT and exFAT, too.
- With and without #1311 and #1361 (both change vnode reference code).
- REVIEW.md, PR.md, then ask the user.

## More runs with the fix (2026-12-15)
The page writer test kernels (diag3, diag4) included this fix: 9 full runs of 10 min on two disks (4 on VM 108, 5 on
VM 109), no deadlock. One more ended early with the page writer panic
(page-writer-foreign-page left out on purpose).

## Needs page-writer-unwritable-rest first (2026-12-16)
Seen by nvmm-audit on VM 109 without it (page-writer-busy-vnode-deadlock/): a
write holds the BFS journal and waits for the quota, the undertaker waits for
the journal to free a vnode, the page writer cannot write that vnode's pages.
This fix gives the undertaker more vnodes to free, so alone it could trade one
deadlock for that one. page-writer-unwritable-rest takes such pages out of the
quota. All runs of this fix so far included it (and page-writer-foreign-page),
so there is no result for this fix alone.
Order: page-writer-foreign-page, page-writer-unwritable-rest, then this one.

## Soak with all fixes (2026-12-16)
soak of all fixes together (perf-pw4, main 4641666a1f: page-writer-foreign-page, page-writer-unwritable-rest, vfs-notifier-vnode-free, page-writer-failed-writes, vfs-unmount-root-ref, usb-disk-removed-request), x86_64, kernel e54d3dfe, 2026-12-16, 6 phases x 300 s on two disks: 1030 copies, 2 bad (both disk full), no hang, no panic, same after remount. No "failed to write" line, so the fail-fast code did not fire on working disks. Output: page-writer-failed-writes/evidence/soak-all-108.out
Still to do there: unmount after deleting a busy file (running), FAT, exFAT, 32-bit.

## Unmount right after deleting busy files (2026-12-16, x86_64, VM 108)
unm-remote.sh: three files deleted while dd writes them, then unmount; 60
rounds per file system. With: kernel e54d3dfe. Without: a497fc5d (same page
writer fixes; also without page-writer-failed-writes and vfs-unmount-root-ref).

| | refused at first, with | without | longest, with | without |
|---|---|---|---|---|
| BFS | 7 | 7 | 1997 ms | 572 ms |
| FAT | 14 | 10 | 1357 ms | 818 ms |

A refused unmount worked when tried again. No damaged or leftover file,
checkfs clean. So the refusals are not new. The longest times are one value
each, and the kernels differ in more than this fix: repeat before claiming
anything. exFAT not tested: mkfs failed.

## How often without this fix (2026-12-16, x86_64, VM 108, kernel a497fc5d)
stress-ng revio, then revio + filerace, on two disks, 2 x 300 s per run: 4
finished runs, no deadlock. (After the first of them checkfs panicked: bfs PR
#1511, not this.) With the earlier runs: 1 deadlock in 8 runs, 4 of them on the
older kernel 64fa6bcf, which had it. So this load is not a usable reproduction;
a direct one is needed: last reference put by the notifier while a growing
write holds the journal and waits for the quota.

## 32-bit soak, 2026-12-16

VM 109 (x86_gcc2), this patch together with the other page writer and vnode patches and the
#1448 set, on build 2914, installed over nightly 2732 (kernel c38b64c3, bfs 2d8da6b7, proven loaded).
6 x 300 s on two disks: 572 copies, 0 bad, same after remount, no hang, 0 panics, 0 "failed to
write" lines, 540447 "is busy!" lines on the serial port. One revio stopped on the full 4 GB disk.
Output: page-writer-failed-writes/evidence/soak-all-109-x86.out

- 2026-12-16: rebased on main bc482efaa7 without conflicts (local branch perf-pw5). #1311 (put_vnode() without locks) is in that main: put_vnode_async() uses the same dec_vnode_ref_count(), only with reenter = false, so the last reference still goes to the undertaker. Not yet built or tested together.
- 2026-12-16: exFAT part dropped: gExfatVnodeOps has no io() hook, so exfat_io() and its finished hook are never called (gcc warns about it), and exFAT is read-only here. No exFAT test needed. Checked all users of do_iterative_fd_io(): only bfs and fat put a node in the finished hook in use; btrfs and exfat have io() = NULL, iso9660, udf and userlandfs don't put one there.
- 2026-12-16: the four patches (with the dead exFAT part) build for x86_gcc2 on main bc482efaa7, no new warning in the changed files. kernel_x86 3fdc271b, bfs 18d15b6c, usb_disk eaee5542. Soak on VM 109 running.

## 32-bit soak on main bc482efaa7, 2026-12-16

VM 109 (x86_gcc2), the four page writer/vnode patches alone (perf-pw5, kernel 3fdc271b, bfs 18d15b6c,
proven loaded), 6 x 300 s on two disks: 622 copies, 1 bad (disk full), same after remount, no hang,
0 panics. checkfs -c on both disks: 0 not allocated, 0 already set.
In the serial log, all during revio/filerace:
- 2 x "vm_page_write_modified_page_range: failed to write 8 pages ...: General system error". The log
  line is new with page-writer-failed-writes; main drops this error silently. Why the write failed is
  not known yet (the file could have been cut at that moment).
- 984 x "bfs: Could not find value in index", none in the joint build soak earlier that day. Looks
  like the bug of #1502 (filerace); not checked. These patches do not touch BFS indices.
Output: page-writer-failed-writes/evidence/soak-newmain-109-x86.out

## Direct reproduction, 2026-12-16, VM 109 (x86_gcc2)

`load.sh 1200` (stress-ng revio + filerace on a 4 GiB scratch BFS and /boot, plus copies) on nightly 2732 + PR 1 +
bfs-abort-group-counters, without this patch: deadlock about 8 minutes into the load. No disk reads or writes from about 11:12
until it was stopped at 11:28. Stacks: evidence/deadlock-109-2026-12-16.txt. The circle:
1. stress-ng 318 holds the BFS journal lock (mutex 0x82960c44, holder 318) in Inode::WriteAt() and waits in
   ModifiedPageQueue::WaitIfOverQuota() for the page writer (queue 0x82960b60).
2. The page writer of that queue (thread 55) waits in PageWriterRun::Go() for its writes to be reported finished.
3. The thread that reports them, "scsi notifier 2" (54), is in iterative_io_finished_hook() -> put_vnode() -> free_vnode() ->
   bfs_remove_vnode() -> Transaction::Start(), and waits for the journal lock of 1.
The vnode undertaker waits for the same lock, so deleted files stay busy and "vnode ... is busy!" is logged without end.
With this patch the notifier leaves the freeing to the undertaker, so 3 cannot wait for 1. To do: the same load with this patch,
60 minutes or more.

- 2026-12-17: rebased on main 535b0729ea without changes (branch pw-stack, on top of page-writer-unwritable-rest). No kernel change in main since 3e9fde9135. Not yet built there.

## The same load with this patch, 32-bit, 2026-12-17
VM 109 (x86_gcc2), kernel 38e9d12c (main 535b0729ea + page-writer-unwritable-rest, this patch, page-writer-failed-writes,
block-cache-failed-read), the load of "Direct reproduction" for 3 x 1200 s: no deadlock, 0 panics. 212 copies, 33 not complete, each with
cp's "No space left on device" on the 4 GiB disk; revio ended early there in each phase for the same reason, so the scratch disk had less
load than meant. checkfs -c of both disks with full output: exit 0, 0 not allocated, 0 already set. Without the patch: deadlock after
about 8 minutes (one run, older base). Output: evidence/load-fixed-109-2026-12-17.txt
The VM was slow: several times no ssh login for 5 to 10 minutes while it went on writing. In the kernel debugger the page writers were
printing "vnode ... is busy!" (about 2000 to 3000 lines a second to the serial port), and the holder of the journal lock changed, so it
was no deadlock. How much of that is the serial port: not measured. The log flood should be fixed on its own.

## x86_64, 2026-12-17
VM 108 (x86_64), kernel f6243f7a (main 535b0729ea + page-writer-unwritable-rest, vfs-notifier-vnode-free, page-writer-failed-writes, block-cache-failed-read): the same load for 3 x 1200 s after a 30 minute soak: no deadlock, 0 panics, 142 copies, 11 not complete, all disk full; checkfs -c of both disks exit 0, 0 not allocated, 0 already set.
No run without the patch was done on this kernel. Output: page-writer-failed-writes/evidence/soak-load-108-x86_64-2026-12-17.txt. Still to do: FAT, REVIEW.md, PR.md.

- 2026-12-17: vfs-notifier-vnode-free.patch is now the version on main 4015550761 (stack, in this order: page-writer-unwritable-rest, vfs-notifier-vnode-free,
  page-writer-failed-writes, block-cache-failed-read; each applies on top of the ones before). Content unchanged from the commits soaked
  today on 635ffd7496 (VM 108 kernel a75ae6c3, laptop) and 09aa9c9e4f (VM 109, kernel 9efd8f98).

## FAT soak, x86_64, 2026-12-17: stopped by a FAT deadlock (not in this change)
VM 108, pw-stack6 on main 4015550761 (kernel d5bd1c49, bfs 767282db, fat 234b4ccc, put_vnode_async and SetUnwritablePages proven in the
kernel). Scratch disk formatted FAT, 6 x 300 s soak planned. The first phase (stress-ng --revio 2 on FAT and /boot) hung after the /boot
half finished (passed 2, failed 0). Kernel stacks (evidence/fat-deadlock-kdl-108-x86_64.txt):
- sync (487): dosfs_sync() holds the "FAT volume" mutex and pm_fatlock (writer), sync_all_files() -> file_cache_sync() ->
  FileMap::Translate() waits for the file's "file map" mutex.
- page writer of the scratch disk (51): WriteAsync -> FileMap::_Cache() holds that mutex -> dosfs_get_file_map() -> get_nth_fat_entry()
  waits for pm_fatlock (reader).
- both stress-ng revio processes wait for the FAT volume mutex in dosfs_read_fs_stat().
Lock order fatlock -> file map in dosfs_sync(), file map -> fatlock in the page writer: any page writer run on a FAT file during sync can
do this; none of the four commits touches FAT or the file map. Still to do: the same phase on plain main to show it there, then a FAT fix
(own folder); FAT soak of this change after that. VM rolled back, released to headless-boot.
- 2026-12-18: PR.md draft written (ABI note for put_vnode_async in headers/os; Other systems still to verify). Left: FAT soak with #1615, REVIEW.md, test summary.
- 2026-12-18: Other systems checked against the sources (Linux fs/file_table.c __fput_deferred(): delayed_fput_list from interrupt/kthread; FreeBSD vfs_subr.c vput_final()/vdefer_inactive(): VI_DEFINACT, syncer). PR.md updated. Left: FAT soak with #1615 (VM needed), REVIEW.md, test summary.
- 2026-12-18: the exFAT hunk was still in the commit (the 12-16 drop was not applied): removed now, message says why (exfat's io() is not in gExfatVnodeOps). Commit b508bd66e3 (was ab67f6199f); exfat is not in the tested packages, so the soaks are unaffected.

## REVIEW.md check (2026-12-18, current REVIEW.md from PlanAndGovernance)
- §1: Signed-off-by and Assisted-by in the commit (b508bd66e3); no ported code; PR.md has Problem, Fix, ABI impact,
  Found by / Standard / Other systems, Revert plan, How this was tested (to fill), Known limits.
- §2: 7 files, +56 -2: normal review.
- §3/§4: src/system/kernel/fs and headers/os/** = high-risk paths: 2 approvals, real hardware, stress run, revert
  plan, and the ABI-impact note headers/os asks for (in PR.md: new export put_vnode_async(), nothing existing changes).
  Stress: 32-bit direct reproduction (deadlock without, 3 x 1200 s clean with), x86_64 3 x 1200 s, 32-bit and
  x86_64 soaks. Real hardware: laptop soak of the stack on 635ffd7496 (2026-12-17). Revert plan: one commit.
  Tier 1: x86_64 and x86_gcc2 done (in the page writer stack); FAT soak on main + #1615 + #1657 running (VM 108).
- §9: 1 error paths: none new (put_vnode_async returns what dec_vnode_ref_count gives); 2 locks: the finished
  hook drops the node lock before the put, as before; the async put takes no FS lock in the notifier; 3 teardown:
  unmount waits for the undertaker as for any queued node (tested: "Unmount right after deleting busy files");
  4 lifetimes: the reference is the one bfs_io()/fat io took, dropped once; 5 n/a; 6 n/a; 7 n/a; 8 ABI: new
  function only, documented in fs_interface.dox, fs_shell and userlandfs emulation updated; 9 tree style;
  10 reproduction and after-fix runs in STATUS.

## FAT soak A/B, x86_64, 2026-12-19 (VM 108)
Full FAT soak (fatsoak-remote.sh, 6 phases x 600 s, scratch disk mkfs FAT32 4 GiB, plus /boot BFS and 32 MiB copy checks).
Both builds on main 1bc93cc89c + the FAT stack (8e4533efab = #1615, 874e907783 = #1657, block cache 6aa4512c45, FAT fixes
b3c0bf642b cae9ca4aec 25cd66887e 4319173098 fa279bd1c6), #1686 (3da04ae6cd) and #1592; no page-writer-unwritable-rest.
- base (no notifier fix; put_vnode_async 0 in vfs.cpp): kernel ad2d2d45, bfs 83642875, fat 5759e000.
- fix (+ 6f2692005e = this commit; put_vnode_async 2 in vfs.cpp, 1 in fat): kernel e1bcdc7b, bfs 156a496c, fat 4abbbe18.
Each was installed over nightly 2732 and proven in place by md5 before the soak.

| | revio | filerace | hdd | meta | mmapmix | memory | copies / bad | panics | checkfs -c /boot before / after |
|---|---|---|---|---|---|---|---|---|---|
| base | pass | pass | pass | pass (link skipped) | pass | pass | 1790 / 0 | 0 | exit 0 / exit 0 |
| fix | pass | pass | pass | pass (link skipped) | pass | pass | 1642 / 0 | 0 | exit 0 / exit 0 |

FAT file after unmount and remount: same md5 on both. 0 "is busy" lines on both. So no difference: this load does not
reach the notifier race (rare, see "How often without this fix"); the result is that the fix adds no regression on FAT
and works without page-writer-unwritable-rest under this load (the 2026-12-16 worry). Full output with all checkfs lines:
evidence/fat-soak-ab-108-x86_64-2026-12-19.txt. VM rolled back to stock after.
32-bit FAT soak of the same stack (nfn-fix): queued on VM 109.

- 2026-12-19: PR.md: "Depends on #1593" and the test summary written. Open before the PR: 32-bit FAT soak (nfn-fix, queued on
  VM 109), x86_gcc2 build of fs_shell tools and userlandfs server, a fresh REVIEW.md/duplicate check on the current main, rebase.

## 32-bit FAT soak without #1593: hang on the journal circle (2026-12-19, VM 109)
Stack nfn-fix: the x86_64 "fix" stack above (this change + FAT stack + #1686 + #1592, no #1593), x86_gcc2, kernel
2e6f828d, bfs 7129d0b1, fat 5acb7dcb, proven in place; negtrunc PASS on FAT and BFS; checkfs -c /boot exit 0 before.
Hung about 15 minutes in (phase 2: revio 1 + filerace 2, plus copies). Both vCPUs busy, almost no disk I/O, no ssh.
Kernel debugger (evidence/hang-without-1593-109-x86-2026-12-19.txt):
- stress-ng 1578 holds "bfs journal" of /boot: bfs_write -> Inode::WriteAt -> cache_io -> WaitIfOverQuota (queue 0x80a51518);
- page writer 55 (/dev/disk/scsi/1/0) waits with a 3 s timeout in _PageWriter, so it loops without writing;
- vnode undertaker 16: free_vnode -> bfs_remove_vnode -> Transaction::Start, waits for the journal;
- low resource manager 12: free_unused_vnodes -> bfs_put_vnode -> Transaction::Start, waits for the journal;
- cp, syslog_daemon and 15 more stress-ng threads wait for the journal.
This is the circle of page-writer-busy-vnode-deadlock/README.md, which #1593 breaks, and what "Needs
page-writer-unwritable-rest first" above predicted for this change without #1593. The x86_64 FAT soak without #1593 did
not hit it (one run). Not a FAT or notifier bug: the circle also happens on stock main (that README).
After the reset: checkfs -c /boot exit 0, 0 not allocated, 0 already set ("could be freed" 536164 -> 3447792: files open or
removed-but-open at the reset). VM rolled back to stock. Soak output: evidence/hang-without-1593-109-x86-2026-12-19-soak.txt.
Next: the same 32-bit FAT soak with #1593 added (branch = nfn-fix + #1593), when VM 109 is free again.

## 32-bit FAT soak with #1593 (2026-12-19, VM 109, stack nfp-fix = nfn-fix + #1593 70269628d5)
Two runs, x86_gcc2, bfs 7129d0b1, fat 5acb7dcb, each proven in place; negtrunc PASS on FAT and BFS; checkfs -c /boot exit 0
before each.
- Run 1 (kernel e2ae24b1): PANIC 12 minutes in (phase 2: filerace 2 + revio 1):
  `ASSERT FAILED (vfs.cpp:1133): oldRefCount > 0; vnode 0xe00a6068`, stress-ng thread in
  _user_close -> close_fd_index -> put_fd -> dec_vnode_ref_count. A reference was put once too often. The vnode
  (mount, id) was not read: the script typed into the debugger wrongly. VM reset and rolled back.
  Evidence: evidence/panic-refcount-109-x86-2026-12-19-run1.txt.
- Run 2 (same source, kernel 2948dc9d): full soak finished, 56 min. Every stressor passed on both disks except FAT revio
  (ENOSPC, fat-revio-enospc/); 1062 copies, 0 bad, file the same after remount, 0 panics, 4 "is busy" lines;
  checkfs -c /boot after a restart exit 0 (0 not allocated, 0 already set). No journal hang (run without #1593 hung).
  Evidence: evidence/fat-soak-1593-109-x86-2026-12-19-run2.txt.
Open doubt: is the run 1 panic caused by this change? Reading so far: put_vnode_async() drops exactly the reference
that bfs_io()/dosfs_io() took with acquire_vnode() on the same id (FAT's de_inode is the fixed vnode id; only the
vcache location changes), and acquire_vnode() would have panicked on a 0 count. #1593 does not change reference
counts. Next: the same soak without this change (nfq-fix = nfn-base + #1593), queued on VM 109; more runs of both
if neither shows it. No PR while this is open.

## 32-bit A/B half without this change (2026-12-19, VM 109, stack nfq-fix = nfp-fix minus 6f2692005e)
Same stack as the two runs above, only this commit left out: kernel 615823e1, bfs 03eb478a, fat afc7844b
(put_vnode_async 0 in vfs and fat; #1593 present), proven in place; negtrunc PASS; checkfs -c /boot exit 0 before.
DEADLOCK 15 minutes in (phase 2: filerace + revio 1); both vCPUs idle, no disk I/O, no ssh. Kernel debugger
(evidence/deadlock-without-change-109-x86-2026-12-19.txt) shows the circle this change is for:
1. syslog_daemon (92) holds "bfs journal" of /boot: bfs_write -> Inode::WriteAt -> cache_io -> WaitIfOverQuota;
2. page writer 55 (/dev/disk/scsi/1/0) waits in PageWriterRun::Go() for its writes to be reported finished;
3. "scsi notifier 2" (54): IOSchedulerSimple::_RequestNotifier -> NotifyFinished -> do_iterative_fd_io_finish -> bfs
   iterative_io_finished_hook -> put_vnode -> dec_vnode_ref_count -> free_vnode -> bfs_remove_vnode ->
   Transaction::Start: waits for the journal of 1.
The vnode undertaker, cp, sed and 16 stress-ng threads wait for the journal too. After the reset: checkfs -c /boot exit 0,
0 not allocated, 0 already set. VM rolled back to stock.

### Summary of the 32-bit FAT soaks (same base, x86_gcc2, spinning disk)
| stack | result |
|---|---|
| without this change, without #1593 and without #1592 (nfv-fix, early morning) | hung on the block cache bug #1592 fixes |
| with this change, without #1593 (nfn-fix) | hung at 15 min: journal circle of #1593 |
| with this change, with #1593 (nfp-fix), run 1 | PANIC at 12 min: vnode ref count below 0 from close() |
| with this change, with #1593 (nfp-fix), run 2 | full soak passed (only FAT revio ENOSPC, known) |
| without this change, with #1593 (nfq-fix) | hung at 15 min: THIS change's notifier circle |
So with #1593 the notifier circle is the remaining hang, and this change removes it. The open doubt is the run 1 panic:
not yet seen without this change, but the no-change run hung at 15 min, before it could show it. Next: more runs of
nfp-fix (with this change) to see how often the panic comes, with the fixed capture (vnode, mount, bt); and read the
put paths for a double put that the async free could expose (a removed node queued for the undertaker is still in the
hash; anything that takes a reference to a queued node without get_vnode()'s busy check would be one).

## Run-1 refcount panic: reading so far (2026-12-19)
The panic (vfs.cpp dec_vnode_ref_count ASSERT oldRefCount > 0, from stress-ng close() -> put_fd) means a reference
was dropped one time too many, or the node was already freed (free_vnode() leaves ref_count at -1; the assert prints
the same for both). Read and ruled out:
- A second call of the finished hook: do_iterative_fd_io() calls the file system's hook once on every path (early
  B_FILE_ERROR before our finish callback is installed; iterate error -> SetStatusAndNotify once; IORequest
  NotifyFinished() has ASSERT(!fIsNotified)). bfs_io() and dosfs_io() take the reference right before
  do_iterative_fd_io() and drop it only in the hook; their earlier error returns take none.
- put_vnode_async() looks the node up at once (not later), so a reused id cannot get the put.
- fs_unmount() freeing nodes queued for the undertaker: a queued node is busy, so unmount returns B_BUSY.
- The lockless drop in dec_vnode_ref_count() (4513f32128, in main since 2026-12-12, not in the stock 2732 kernel):
  a drop without locks happens only above 1, the last one is taken under the vnode lock, get_vnode()'s lockless
  increment only above 0; every interleaving checked keeps the count right.
No cause found by reading. Not seen again in the full run that followed. Next: the 1-minute revio load (fat-revio-enospc
STATUS) on this stack, 2 runs with a serial log and a panic capture that reads the node (`vnode <address>`: mount, id,
flags) and the backtrace. No PR while this is open.

## Two more 32-bit runs, 2026-12-19 18:39 and 19:04 (VM 109, nfp-fix, kernel 2249a8dd, bfs 7129d0b1, fat 5acb7dcb)
Load: revio 2 on FAT alone for 10 min, then revio 2 on FAT + revio 2 on /boot for 10 min (fat-revio-enospc
undertaker-remote.sh), serial log, panic capture ready. Both runs: no panic, no hang, every phase ended; checkfs -c
/boot exit 0 before each (0/0, 1060454 could be freed, same as on stock). The stock kernel panicked under the same
load within 1 minute (block-cache-unused-write-assert, fixed in this stack by its v2). The run-1 refcount panic did
not come back: so far 1 panic in 4 runs of this stack (2 soaks, 2 of these runs). Still open.
evidence/revio-fat-boot-nfp-fix-109-x86-2026-12-19.txt

## j231 (nvmm-audit joint 32-bit run, VM 109, 2026-12-21): clean
32-bit main 1c67d1c1fa + 25 commits incl. this change (6f2692005e) and block cache v3: 6 USB unplug rounds, then
6 x 300 s soak (scratch + /boot): 676 copies 0 bad, 0 PANIC/ASSERT in 43845 serial lines, checkfs exit 0. Refcount
panic not seen: now 1 panic in 5 runs of stacks with this change. Evidence: usb-disk-removed-request/evidence/j231-*.

## j232 + t233 (nvmm-audit joint tree, 2026-12-21): clean, incl. real hardware
j232 VM 108 emulated USB clean. t233 laptop x86_64, j231 tree (this change included): USB disk pulled by hand 3x during
cp -r: volume unmounted itself, copy stopped, sync done, 0 panics; checkfs exit 0 after each re-plug. Evidence:
usb-disk-removed-request/evidence/t233-* and j232-*.

## Seen again 2026-12-22, with #1657 in (evidence/vm110-bsl2-base2-hang-2026-12-22.txt)
VM 110 x86_64, main 4e920a21cf + #1495 + #1657 + #1772 + block cache v3 (the BFS short-write soak's base build),
bfslite load on a BFS scratch + /boot: hung after 8 min. Same circle: "scsi notifier 2" (53) in
IOSchedulerSimple::_RequestNotifier -> IORequest::NotifyFinished -> iterative_io_finished_hook -> put_vnode ->
free_vnode -> bfs_remove_vnode -> Transaction::Start, waiting for "bfs journal"; its holder, stress-ng 516, is in
bfs_write -> Inode::WriteAt -> FillGapWithZeros -> cache_io -> write_to_cache -> vfs_read_pages -> IORequest::Wait,
for a request whose notification thread is 53. The undertaker (17) and 20 more threads wait for the journal.
So #1657 (undertaker side) does not cover this path; with #1657 in, the earlier worry that this fix hands the free
to the undertaker and makes that circle more likely is covered too. This fix should go forward: next, rebase onto
main, soak A/B on the full stack (both archs), then PR.
Rebased 2026-12-22: branch vnf2 = main 4e920a21cf + bc1b26ef17 (cherry-pick of b508bd66e3, clean, 7 files). Duplicate
check repeated (RenkuOS PRs: put_vnode_async, iterative_io_finished_hook, notifier vnode): none; #1361 and #1311
(merged, mine) touch put_vnode/free_vnode but not this path; nvmm-audit's #1657 covers only the undertaker side.

## Laptop (real hardware), fix only, 2026-12-22: clean
x86_64 laptop, base build of the A/B (main 4e920a21cf + #1495 + #1657 + #1772 + block cache v3) + this change: kernel
82b8fd3b, bfs 427e44eb, fat a7523cd4, proven loaded by md5 after the reboot. Fix only: the base can hang (the bug) and a
hung laptop needs a person. Load: bfslite (filerace, hdd, meta, mmapmix, 4 x 300 s) on a BFS partition of the USB disk
(mkfs gave 2.0 GiB) + /boot (NVMe BFS), 2 runs. Both ran to the end (21 min each), no hang, PANIC lines 0 in the live
syslog; every stressor passed on both disks; after each run unmount at the first try, remount: last copy the same,
checkfs exit 0 on the scratch (0/0/0) and on /boot. 24 bad copies on the scratch, all 24 with "cp: No space left on
device" (the small scratch filled; same as the earlier soaks). Stock 3365 restored after (ea0c935c 8d4446d7 e0d219b7),
checkfs /boot exit 0. Evidence: evidence/laptop-fix-bfslite-2026-12-22.txt, evidence/lapbfslite-remote.sh.
VM 110 A/B (3 runs each) running.

## VM 110 x86_64 A/B, 3 runs each, 2026-12-22: no hang on either side (evidence/vm110-ab-6runs-2026-12-22.txt)
Base = the build that hung in bsl2 base2 (main 4e920a21cf + #1495 + #1657 + #1772 + block cache v3: kernel fc554d93,
bfs 04ef8464, fat 0173508a); fix = base + this change (kernel 82b8fd3b, bfs 427e44eb, fat a7523cd4). Each proven
loaded by md5 after the reboot. bfslite (4 x 300 s, BFS scratch + /boot), fix first. All 6 runs ran to the end (22-26
min): panics 0, serial log 0 PANIC in 5143 lines, checkfs exit 0 (scratch after remount, /boot) every run. Bad copies
8-12 per run, each with a "No space left on device" (full scratch), on both sides.
Result: the base did not hang in 3 runs (so far 1 hang in 5 base runs of this load); the A/B does not show the fix
working, only that it changes nothing else (with the laptop: 5 clean fix runs). Next: a targeted reproducer that makes
the circle likely (FillGapWithZeros under the journal while removed-but-open files see their last I/O finish), before
the PR. Not opening a PR on the soak alone.

## Seen on current main, 2026-12-22 16:40 (evidence/vm110-main41e3-hang-2026-12-22.txt)
VM 110 x86_64, main 41e3a916cf + #1495 + #1657 + #1772 + the bfs index walk-error change (a soak for that change; this
fix NOT in it), kernel b2647534, bfs 0c4d0cfa. bfslite filerace phase hung after about 5 min, VM otherwise responsive
(ssh, load 0.07). KDL: "scsi notifier 1" (50): IOSchedulerSimple::_RequestNotifier -> IORequest::NotifyFinished ->
do_iterative_fd_io_finish -> iterative_io_finished_hook -> put_vnode -> dec_vnode_ref_count -> free_vnode ->
bfs_remove_vnode -> Transaction::Start -> Journal::Lock, waiting for "bfs journal", held by stress-ng 637 in
bfs_write -> Inode::WriteAt -> file_cache_write -> vfs_write_pages -> IORequest::Wait. Undertaker (17) and 16 stress-ng
threads wait for the journal too. Same circle as the 4e920a21cf sighting, now on current main with #1657: the fix is
still needed. This is the reproduction the PR was waiting for (hang on main without the fix); the 6-run A/B and the
laptop show the fix changes nothing else. Next: PR.md update with both sightings, then open (both archs: the 32-bit
run of this fix is in the page writer stack runs above; re-check before opening).

## 2026-12-22 evening: PR.md rewritten (both circle variants, Depends on #1657 since #1593 merged, current-main
reproduction, A/B, laptop). Rebased: vnf3 = main b2f4bd0324 + 498ef4a5eb (clean). Open before the PR:
1. The 2026-12-19 run-1 ref-count panic (1 in ~13 runs with this change since). More runs now: vn3-110.sh, 4 x bfslite
   on vnf3s (main b2f4bd0324 + #1495 + #1657 + #1772 + this change; kernel 545b33f3), queued on VM 110; panic capture on.
2. fs_shell tools and userlandfs server for x86_gcc2: not built yet (x86_64 built).
3. Duplicate check on the current main, REVIEW.md pass.

## Soak on current main, VM 110 x86_64, 2026-12-22 (evidence/vm110-currentmain-soak-2026-12-22.txt)
vnf3s (main b2f4bd0324 + #1495 + #1657 + #1772 + this change), kernel 545b33f3 / bfs 965a4fee / fat a7523cd4, md5-proven
loaded. bfslite (filerace, hdd, meta, mmapmix) on a 4 GiB BFS scratch + /boot.
- Runs 1-3: each ran to the end (23-24 min), no hang, no panic (serial 0 PANIC), checkfs -c exit 0 on both volumes;
  copies 300/306/254, bad 17/13/12, every bad one "No space left on device".
- Run 4: stopped 4 minutes in, not by the test: the host killed my job script for low memory. VM rolled back.
So with this change, since the 2026-12-19 run-1 ref-count panic: 3 more clean runs on current main (none of the panic).
A 4th run can follow when VM 110 is free again.

## Rebase + review pass, 2026-12-22 evening
- vnf3 = main b2f4bd0324 + the change, now 1081d933c2: the commit message names both holders (its own write / gap
  fill, or the page writer over quota), as seen on current main; code unchanged (diff of the amend empty).
  Patch regenerated: 0001-kernel-fs-do-not-free-a-vnode-in-the-I-O-notifier.patch (replaces vfs-notifier-vnode-free.patch).
- Duplicate check on 2026-12-22: RenkuOS open + merged PRs (put_vnode_async, iterative_io_finished_hook, notifier
  vnode), main (no put_vnode_async), none. #1770 (Haiku imports) touches bfs_remove_vnode() and another part of vfs.cpp,
  not this path; it merges cleanly with vnf3.
- REVIEW.md: intake = own finding (stress soak), claimed in IN-PROGRESS; size 7 files, +56/-2; §3: direct reproduction
  without / clean with on x86_gcc2, x86_64 A/B, 3 clean runs on current main, laptop (real hardware), FAT soaks, unmount
  rounds; §4 kernel/fs: ABI section (new exported function, nothing changed), revert plan; trailers Assisted-by +
  Signed-off-by; code lines <= 80 cols, message lines <= 80.
- Completeness: siblings checked in vnf3: of the do_iterative_fd_io() users, btrfs (unlocks only), iso9660 and udf
  (empty) do not put a node, exfat puts one but its hook is unreachable; userlandfs forwards to the server; error
  path: put_vnode_async() on a missing vnode panics like put_vnode(); lock: takes sVnodeLock like put_vnode(); 32/64-bit
  kernel and bfs/fat built on both.
Still open: x86_gcc2 build of the fs_shell tools and the userlandfs server (VM 109: waits for the ssh key, user decision
2026-12-22 keys only). Then the PR.

## x86_gcc2 userland build, VM 109, 2026-12-23
vnf3 (code identical to 1081d933c2; the bundle had the commit before the message amend) in ~/perf32/tree: <build>bfs_shell,
<build>fat_shell, userlandfs_server, libuserlandfs_haiku_kernel.so all jam exit 0. The changed files were compiled
(bfs/fat kernel_interface, vfs.cpp of fs_shell, haiku_kernel_emu). Only warning: fat kernel_interface.cpp:1205/1206 unused
bsdVolume/bsdNode, in an unchanged function (on main too). All open items done: opening the PR.

## SUBMITTED 2026-12-23 as RenkuOS PR #1875 (head 1081d933c2, base main 1de195b389, depends on #1657)

MERGED 2026-12-23 19:52 UTC as 114697e827 (approved by 12akakor and KevinAdams05); moved to merged/ by the PR watcher.
