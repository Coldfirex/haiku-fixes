# Opening a file without cache never returns when its data cannot be written back

Status: fix written 2026-12-17 (perf-scaling, branch vm-write-error-report, on top of page-writer-failed-writes), not built, not tested. Not caused by our patches: the loop is in main (535b0729ea), read there;
seen on a test kernel with page-writer-unwritable-rest, vfs-notifier-vnode-free and page-writer-failed-writes.

## What happened
VM 109 (x86_gcc2, kernel 3bfce31b), trunc.sh of fuzz/bfs/image-io-deadlock, round 1: `mount` of a disk image in a file used one of the
two CPUs for 8 minutes, until the VM was reset. The rest of the system kept working. Stack of mount:
PageWriteTransfer::AddPage <- vm_page_write_modified_page_range <- vm_page_write_modified_pages <- VMCache::FlushAndRemoveAllPages
<- file_cache_disable <- bfs_open (O_NOCACHE) <- DeviceOpener::Open <- bfs_mount.
Writing 7155 pages of the image file failed every time with "Bad data": the file has more than 1036 block runs, the double
indirect range bug of #1493 (open). #1493 removes this cause; a disk that fails writes should have the same effect (not tested).

## Cause
FlushAndRemoveAllPages() repeats until no page is left and stops if vm_page_write_modified_pages() returns an error. But that one
always returns B_OK: failed pages go back to the modified state and the error is dropped. So the loop never ends, and
file_cache_disable() holds on to the caller.
The same dropped error means that fsync() returns 0 for data that could not be written (VMCache::WriteModified()), from reading.

## Fix idea
vm_page_write_modified_page_range() returns the error of the failed pages. page-writer-failed-writes already collects it for its
log line, so this goes on top of it. Then FlushAndRemoveAllPages() ends, and fsync() and msync() report the error.
To check first: every caller (vfs.cpp sync and free_vnode, vm.cpp msync and cut_area, file_cache.cpp), a short write because the
file was cut must stay no error, POSIX fsync() (EIO), what Linux and the BSDs do.

## Duplicates
RenkuOS PRs searched 2026-12-17 (FlushAndRemoveAllPages, file_cache_disable, fsync error): none. Upstream Haiku still has
FlushAndRemoveAllPages(); whether it was changed there, air/OS and R5OS: to do.

## Fix, 2026-12-17 (vm-write-error-report.patch)
vm_page_write_modified_page_range() returns the error it already logs. Callers read:
- FlushAndRemoveAllPages(): stops and returns it; file_cache_disable() passes it on, so open() with O_NOCACHE fails.
- VMCache::WriteModified() -> file_cache_sync() -> fsync() of bfs, ext2, fat, ntfs, nfs4, userlandfs: now report it.
- msync() with MS_SYNC (vm.cpp): reports it. delete_area(), sync, freeing unused vnodes and file_cache.cpp ignore the result, as before.
A short write because the file was cut is still no error. Open question: an image file that stays too short would then still loop.
To test: an image file that cannot be written (#1493 reproducer, or a disk that fails writes): mount and fsync() with and without it,
both architectures; soak; then REVIEW.md and PR.md.

## First test, VM 108 (x86_64, SSD), 2026-12-18: fsync() now reports the failed writes
vwer.sh: kernels built in one tree from vm-write-error-report (fix, 216731bc65, kernel 370332d5) and its parent
(base, 5bffbec16e, 848b4e06), both on perf-main, packed into the 2914 package; md5 checked after the restart.
New BFS on the scratch disk (SATA), sata0 throttled to 512 B/s for 300 s (past the 20 s AHCI timeout), meanwhile
fsyncerr writes 4 MiB and calls fsync().
- base: fsync() = 0 after 285 s, although 14 AHCI timeouts failed the writes: the data is not on disk and the
  caller is told it is.
- fix: fsync() = -1, "Device timeout", after 286 s.
- open(O_NOCACHE) was not tested: it ran after the throttle had ended (fsync took the whole stall). Next run:
  O_NOCACHE in a second process during the stall; then x86 gcc2, soak, REVIEW.md, PR.md.
Evidence: evidence/vwer-108-x86_64.txt, vwer.sh, fsyncerr.c.

## Run 2, VM 108, 2026-12-18: fsync again; O_NOCACHE not decided by a 300 s stall
fsync() and open(O_NOCACHE) in two processes during the 300 s stall. fsync: fix -1 "Device timeout", base 0,
both after 285 s. open(b, O_NOCACHE): 3 (success) after 285 s with BOTH kernels: each write request times out
after 20 s, 14 in a row fill the stall, and the retry after it runs on a working disk. A stall is a transient
failure; the endless loop needs writes that keep failing. Next: a 900 s stall, so that base keeps retrying
while fix should return the error after its first round. Evidence: evidence/vwer-108-x86_64-run2.txt.

## Run 3, VM 108, 900 s stall, 2026-12-18: a slowed disk cannot show the loop
fsync(): fix -1 "Device timeout", base 0 (third time). But fsync and open(O_NOCACHE) returned at 889 s with
BOTH kernels, i.e. when the stall ended: each request hangs until the disk answers again and the error only
surfaces then, so there is no fast-failing round for the fix to stop after. The O_NOCACHE loop needs writes
that fail at once and keep failing, as the "Bad data" of the original case (#1493, image file with more than
1036 block runs). Next: that reproducer (fuzz/bfs/image-io-deadlock trunc.sh) with and without the fix.
Evidence: evidence/vwer-108-x86_64-run3-900s.txt.

## Run 4, VM 108 (x86_64), 2026-12-18: the O_NOCACHE loop, reproduced and fixed
vwerfrag.sh: same two kernels (fix 3ccee85f / base fe4e7484). BFS scratch volume with 2048-byte blocks, frag.c
makes a file of 8192 separate runs (the #1493 double indirect case, still open): every write-back of it fails
with "Bad data" ("failed to write 3000 pages"). Then ncopen opens it with O_NOCACHE, as mounting a disk image does.
- fix: open(O_NOCACHE) = -1 "Bad data" after 0.0 s.
- base: ncopen still running after 120 s and after 180 s, load average about 1: the endless flush loop of the
  original case (8 minutes on VM 109 before the reset).
- Side notes: frag stopped early in both ("filler: I/O error", from page-writer-failed-writes below it). The base
  kernel's first boot after the fix run hung at the desktop without ssh; a reset booted it normally. Not looked
  into yet (the stuck laptop looked similar).
Evidence: evidence/vwerfrag-108-x86_64.txt, vwerfrag.sh, ncopen.c (frag.c: fuzz/bfs/vfs-iterative-io/frag.c).
Next: x86 gcc2 (VM 109), soak, REVIEW.md, PR.md; it goes on top of page-writer-failed-writes.

- 2026-12-19: handed over to nvmm-audit (alan-be), who owns it from now on. Branch vm-write-error-report (216731bc65 on 5bffbec16e, 1cf3e0a44c, 2d0f69be56; base 535b0729ea).

## 2026-12-19 nvmm-audit: standalone version on main (branch vm-write-error-alone, 4030c3d499 on main 5e6e94a9e7)
Why: the fix doesn't need page-writer-failed-writes (#1448 series, not submitted), the notifier commit (open refcount doubt)
or #1593. On main, vm_page_write_modified_page_range() collects nothing, so the commit does it itself: status_t error, set
from the first page whose Done() fails, returned at the end. 1 file, +14/-5. Patch: vm-write-error-alone.patch.
Short writes: on main SetStatus() turns a short write into B_ERROR, so it can't be told from a disk error. It now gives
B_PARTIAL_WRITE (as 5bffbec16e does), which is not reported. Everything else treats it as before: Done() fails for any
non-B_OK (the page stays modified, same as with B_ERROR), PageWriterRun only checks Done()'s bool. The dprintf text for such
a page now says "Partial write" in place of "General system error".
Conflicts textually with 5bffbec16e (same lines); whichever goes second is rebased. Same result either way.
Completeness review (4030c3d499):
- Callers on main of vm_page_write_modified_page_range/_pages: file_cache.cpp:317 (sequential write relief, result ignored),
  VMCache::WriteModified() (-> file_cache_sync, and vfs.cpp:1430 free-unused-vnodes / 8237 sync, both ignore it),
  VMCache::FlushAndRemoveAllPages() (stops at the error: file_cache_disable() fails, so open(O_NOCACHE) fails = the fix),
  vm.cpp:3126 delete_area writeback (ignored), vm.cpp:6736 msync(MS_SYNC) (returns it, POSIX EIO).
- file_cache_sync() users now see the error: fsync of bfs, ext2, fat (dosfs_fsync, bwrite in vfs_bio.c -> EIO to its caller,
  dosfs put_vnode returns it but has freed everything already, vcache counts it as an error), ntfs, nfs4, userlandfs. All
  pass it up as the write error it is; none undoes or skips anything because of it.
- A transient error (B_NO_MEMORY for the write) now fails file_cache_disable() instead of retrying: an honest error from
  open(O_NOCACHE), the caller can retry.
- Locks unchanged; no allocation; 32/64-bit: status_t only. 80 columns. Partial write status only inside vm_page_writer.cpp.
- POSIX fsync(): "[EIO] An I/O error occurred while reading from or writing to the file system". Linux reports writeback
  errors in fsync() (errseq_t, since 4.13); FreeBSD's fsync returns the buffer write error.
Duplicates (2026-12-19): RenkuOS PRs (vm_page_write_modified_page_range, FlushAndRemoveAllPages, fsync error): only merged
#322/#343/#996/#1084/#1144 (other changes to the same function). Haiku master 6ed2f74213 and R5OS: same `return B_OK`.
AirOS: fixed differently: write_modified_page_range_synchronously() returns the first failed transfer's error, and
SetStatus() counts a short write that reaches the cache's end as success. So AirOS has this fix already (prior art, to
name in the PR).
Build b170 (VBox, x86_64, tree main 76688df9fd, vm_page_writer.cpp same as 5e6e94a9e7): kernel.m 0c089b9d, kernel.we
eb134d35, 0 warnings in vm/, vm_page_write_modified_page_range 0xbbb -> 0xc3c bytes.
Tests: t170 laptop (stock fsync, main fsync, fix fsync + O_NOCACHE; the unfixed O_NOCACHE loop is not run on the laptop, it
can't be stopped), then VM 108 A/B with the loop (hard reset possible), VM 109 32-bit.
t171 VM 108 (x86_64, SSD, stock 2732), 15:28-15:43, kernels from b170 + bfs main 83642875 (md5 of both checked after each
restart), we1.sh full on the scratch disk (evidence/vm108-t171.txt):
- fix (kernel.we eb134d35): frag's fsync() = "Bad data" (was 0); open(O_NOCACHE) = -1 "Bad data" after 6.4 s; the file
  removed, volume unmounted, checkfs exit 0 (0 not allocated, 0 already set, 112 could be freed: blocks of the removed
  8192-run file, #1493's area, to compare with stock on the laptop); 0 panics.
- main (kernel.m 0c089b9d): fsync() = 0 although the write-back failed; open(O_NOCACHE) still running after 120 s and after
  7 min, load average 1.1 (one CPU in the flush loop), system otherwise answering, 0 panics. Ended by the rollback.
=> fixed on x86_64: fsync() reports the error, the endless loop is gone.
t170 laptop 15:04-15:57: no results. frag's 8192 small files took longer on the USB disk than the driver's 15 min ssh limit,
whose output is only kept at the end. Stock restored. Rerun as t172.
t172 laptop (real hardware, XPS 15 9560, x86_64, USB disk, nightly hrev60072+3092), 15:58-16:08, 2048 extents (still past
the 1036 runs of #1493), run in the background and polled (evidence/laptop-t172.txt):
- stock 3092 (kernel 088ec583, bfs 444af93b): fsync() = 0 ("ok").
- main (kernel.m 0c089b9d + bfs main 83642875): fsync() = 0 ("ok").
- fix (kernel.we eb134d35 + bfs main): fsync() = "Bad data"; 2013 "PageWriteWrapper: Failed to write page: Bad data" in
  the syslog; open(O_NOCACHE) = -1 "Bad data" after 0.6 s.
- all three: file removed, volume unmounted, checkfs exit 0, 0 not allocated / 0 already set / 16 could be freed (the same
  16 with and without the fix, so the "could be freed" blocks come from #1493's file, not from this change; t171's 112 is
  the same thing for 8192 runs). 0 panics. Stock restored and checked.
- The stock and main runs printed no failed-page lines because the syslog rotated during them (we1.sh counts from a line
  number); syslog.1 holds 5826 such lines from those boots, so their writes failed too and fsync() said 0.
=> fixed on x86_64 real hardware.
Next: t173 VM 109 32-bit (queued after perf-scaling), regression soak (fsync() racing truncates must stay error-free).
t174 laptop regression soak (working USB disk, fresh BFS), 16:10-17:00 (evidence/laptop-t174-soak.txt, tests/so1.sh, trfs.c):
trfs = per file a writer (pwrite 64 KiB at random offsets below 8 MiB, fsync() every 8 writes, msync(MS_SYNC) of a shared
mapping every 32) and a thread that ftruncate()s it every 1-5 ms; 4 files; stress-ng --hdd 2 --hdd-opts fsync,wr-rnd alongside.
- fix (kernel.we eb134d35 + bfs main), 1800 s: fsync 37265 / msync 9314 / ftruncate 149009 calls, 0 errors; stress-ng hdd
  passed 2, failed 0; checkfs exit 0, 0/0/0; 0 panics.
- main (kernel.m 0c089b9d + bfs main), 600 s: fsync 12510 / msync 3126, 0 errors; stress-ng passed; checkfs 0/0/0; 0 panics.
- Both kernels: some pwrite() calls return fewer bytes than asked with errno 0 while the file is cut (fix 2309 of 295814,
  main 737 of 99347: the same rate, ~1.3/s). Not from this change; noted in hf TODO as its own item.
- Both kernels log "PageWriteWrapper: Failed to write page: General system error" during the soak (main: 10000+ in one boot,
  the syslog rotated twice); those are page writes cut short by a truncate. The fix boot's lines were rotated away before
  they were read; t173 (VM 109) now counts them by message (so2.sh): with the fix they should say "Partial write".

## 2026-12-19: overlap with page-writer-failed-writes (now also nvmm-audit)

Both change the same SetStatus line (identical change) and the Done() loop of vm_page_write_modified_page_range. Resolved stack
9659fe29a9 on page-writer-failed-writes 78e35d4c43 (on #1593 cb4b69bda9): its failedPages count and one dprintf stay, the first error is
kept and returned. Saved as vm-write-error-alone-on-page-writer-failed-writes.patch. The PR says which goes second.

## 2026-12-19: 32-bit A/B (t177, VM 109 x86_gcc2), PR table filled
Kernels built on VM 109 from main 76688df9fd: kernel.main 3e87b746, kernel.we 5f2a6720 (this fix); bfs.main 03eb478a in both; md5 of
the loaded files checked after each restart.
- we1 (2048-run file, write-back fails with "Bad data"): main: fsync() = 0, open(O_NOCACHE) still running after 2 min (load 0.9).
  Fix: fsync() = -1 "Bad data", open(O_NOCACHE) = -1 "Bad data" after 0.6 s, file removed, unmounted, checkfs -c exit 0,
  0 not allocated, 0 already set (16 could be freed). 0 panics.
- so2 (trfs: fsync/msync racing truncates on a fresh 2048-block BFS) stopped answering on BOTH kernels, ~1-2 min in (as in t176
  with the fix). So the t176 silence is not caused by this fix.
  - main: both CPUs idle (HLT), no KDL entered; the 1 MB previous_syslog is 14548 "PageWriteWrapper: Failed to write page ...:
    General system error" lines.
  - fix: Alt+SysRq+D entered KDL. Thread 457 "trfs pthread" was running in ftruncate: bfs_write_stat -> Inode::SetFileSize ->
    file_cache_set_size -> VMCache::Resize -> _FreePageRange -> vm_page_free_etc (BFS transaction held). The syslog up to the
    halt: 12078 "Failed to write page ...: Data written partially" lines (short writes are B_PARTIAL_WRITE now, as intended).
  - Guess, not proven: per-page dprintf of short writes over COM1 is so slow on 32-bit that the system crawls with the
    transaction held. Next (t178): main's kernel with serial debug output off, and the stack #1593 + page-writer-failed-writes +
    this fix (one line per run). Tracked in TODO as a separate 32-bit hang.
Evidence: evidence/t177-32bit-2026-12-19.txt (driver log, registers, KDL threads + bt).
PR.md: X32 row filled; one line added that trfs hangs the 32-bit VM with and without the change.

## 2026-12-19: t178, the 32-bit so2 hang explained; order settled
main with serial_debug_output false hung in so2 too; #1593 + page-writer-failed-writes + this (stacked 9659fe29a9, kernel 2b126626)
passed so2 (trfs 120 s, syslog +1 KiB, checkfs exit 0) and we1 (fsync "Bad data", open(O_NOCACHE) -1 "Bad data" at once, checkfs exit 0).
The hang is gone with #1593 + page-writer-failed-writes; likely the per-page log line of short writes (serial alone excluded, the two not split). So this PR goes AFTER page-writer-failed-writes,
as the stacked patch vm-write-error-alone-on-page-writer-failed-writes.patch; PR.md says so (#PWFW = that PR's number, to fill in).
Evidence: page-writer-failed-writes/evidence/t178-so2-32bit-2026-12-19.txt.

## 2026-12-19: correction (t179): the 32-bit so2 hang is fixed by #1593 alone
main + #1593 alone passed so2 with 7275 per-page lines; the t178 line above that it is "likely the per-page log line" is wrong.
PR.md now says #1593 fixes that hang. Order stays: after page-writer-failed-writes (textual conflict), as the stacked 9659fe29a9.
Evidence: page-writer-failed-writes/evidence/t179-so2-split-32bit-2026-12-19.txt.

## 2026-12-20: correction again (t180): the 32-bit trfs hang is intermittent, not fixed by #1593
t180, same kernel as t179 p3 (13393007, main + #1593 alone) with bfs main: so2 HUNG (00:10). Tally so far: main 4 of 4 hung,
#1593 alone 1 of 2, #1593 + page-writer-failed-writes + vm-write-error 0 of 2, #1593 + bfs #1658 0 of 1. Too few runs to credit any
patch. Full KDL thread list (first time): no lock waiter; 4 trfs threads wait on cvar:I/O, "scsi scheduler 1" ready, one CPU spins
with interrupts off at 0x81638303 (0x81638309 in t178 ms), an add-on below bfs. Looks like a 32-bit I/O stall on the AHCI scratch disk
(see the AHCI timeout item), not the page writer. Next: listimage 1 saved in the same boot to name the add-on, more runs.
Evidence: page-writer-failed-writes/evidence/t180-trfs-32bit-2026-12-20.txt.

## 2026-12-20: withdrawn, the 32-bit trfs "hang" was a test-harness bug (t184, t185)
There was no hang. My poll counted an empty so2 output file as a missed answer, and so2 writes nothing until trfs ends
(120 s), so 3 empty polls 30 s apart declared VM 109 dead and the script reset a working VM. t184: ping and the ssh banner
answered all through the "not answering" periods, and the c1 run had finished (checkfs exit 0) before the reset. t185, main
3e87b746 + bfs main on the original AHCI disk, with a reset only after 30 misses: 2 of 2 so2 runs finished (trfs exit 0,
checkfs exit 0), /boot fsync and listing at most 1 s, ssh logins 0-1 s with one of 9 probes over 45 s. All earlier hang
results and the per-kernel tallies (t177-t184) are void; the AHCI register-read addresses were just where a busy CPU was.
The short-write counts and the failed-page log counts came from finished runs and stand.
Evidence: page-writer-failed-writes/evidence/t184-t185-trfs-harness-2026-12-20.txt.
- 2026-12-20: the PR.md line saying trfs hangs the 32-bit VM is removed (see above: no hang).

## 2026-12-21: stacked on #1774 (page-writer-failed-writes, opened today); duplicate search repeated
Order: #1593 -> #1774 -> this (9659fe29a9 on 78e35d4c43; the stack merges cleanly onto main c95e0cc8e0).
Duplicates again: RenkuOS PRs for FlushAndRemoveAllPages, vm_page_write_modified_page_range, O_NOCACHE, fsync error,
file_cache_disable, B_PARTIAL_WRITE: only the merged #322/#343/#996/#1084/#1106/#1136/#1144 (other changes) and my own
#1656/#1774. Haiku master 73d5045944 (2026-12-21): vm_page_writer.cpp still ends in `return B_OK`, no fix; its newer
vm/cache commits (cefc4b60c3, d99bb541c2, f6e33e245e) are other changes. AirOS prior art as before.
x86_64 run of the stacked version: VBox build b234 (main c95e0cc8e0 + 3 commits, tree 6f441de67c, 0 warnings; kernel 7de6d48d,
bfs d2f3b2a6), VM 108 t234 (we1 full + so2 600 s) running.
t234 VM 108 (x86_64, stock 3365 + stacked kernel 7de6d48d, bfs d2f3b2a6, md5 checked after the restart):
- we1 full (8192-run file): fsync() = "Bad data"; one "failed to write 7169 pages" summary line + "page writer: failed to write 256
  pages" lines (#1774's per-run lines); open(O_NOCACHE) = -1 "Bad data" at once (0.0 s); file removed, unmounted, checkfs exit 0,
  0 not allocated / 0 already set / 112 could be freed (the #1493 file's blocks, same as t171); 0 panic lines. PASS.
- so2 600 s: NO OUTPUT. The ssh call ran into its 20 min limit (13:10-13:30) and the 30 s panic-line check after it got no answer.
  Not proven a hang (so2 writes nothing until it ends; see the t184 harness lesson): the driver rolled back with no ping/banner check.
  Rerun t235 queued after bfs-reset: so2 under nohup, polled by ping + banner + ssh, serial chardev log, registers before any key.
Evidence: evidence/t234-vm108-stacked-2026-12-21.txt.
t235 (stack, polled, serial log): so2 END after 617 s, fsync 81094 / msync 20273 calls, 0 errors, checkfs exit 0, 0 panics.
t236 (same kernel): PANIC dma_resources.cpp:656 (#1758's bug, first x86_64 reproduction; submitted/dma-overlong-vec/STATUS). t234's
silent so2 was most likely the same. b237 = the stack + #1758 (tree 3e84ffb7bd, checked by a local am; kernel 49002415, 0 warnings):
t237a/b so2 END both, ~82000 fsync / ~20500 msync each, 0 errors, checkfs exit 0, 0 panics. The "write" error counts (911-1172) are the
short pwrite()s with errno 0 while the file is cut: same rate without the fix (t174), own TODO item.
Evidence: evidence/t235-t237-vm108-so2-2026-12-21.txt.

## Completeness review and REVIEW.md pass, 2026-12-21 (stacked commit d622ab53eb = 9659fe29a9 with a corrected message)
Message fixed: it still said this commit marks short writes B_PARTIAL_WRITE, which #1774 does in the stack; same tree as 9659fe29a9,
so every test of 9659fe29a9 applies. Diff vs #1774: SetStatus comment only; doc comment of the function; `error` keeps the first
failure (was the last, used only in #1774's summary dprintf); `return error`. Callers rechecked on the stack: as in the 2026-12-19
review (file_cache write-behind, free unused vnodes, sync, delete_area ignore it; msync and file_cache_sync -> fsync return it;
FlushAndRemoveAllPages stops). bfs_fsync is Inode::Sync() = file_cache_sync() alone, so an error skips nothing.
Intake: Signed-off-by + Assisted-by; 1 file +8/-3; no new file, no SPDX. 80 columns, git diff --check clean, merges onto main
c95e0cc8e0. Kernel VM = high-risk: revert plan, before/after on both arches, real hardware (laptop t172/t174, the same change on
main alone; the stack's only difference is the context of #1774), soaks. Section 9: no lock or allocation change; 32/64: status_t only.
Duplicates: searched again 2026-12-21 (section above): none.

## PR opened 2026-12-21: https://github.com/RenkuOS/Source/pull/1779
Branch Coldfirex:vm-write-error = d622ab53eb on #1774 78e35d4c43 on #1593 cb4b69bda9 (3 commits). Body = PR.md without its title.

## 2026-12-22: rebased onto #1774 v2c
#1779 was on 78e35d4c43 (#1774's first commit before its rebase); #1774 is now d599d86ea9 + b9605a00dd. Rebased:
a9de035b85 (lease d622ab53eb). range-diff: the commit is identical; it touches vm_page_write_modified_page_range() and a
SetStatus() comment, which b9605a00dd does not change. Build b267 (VBox x86_64, main d189dfbbeb + the 3 commits):
kernel 813a67b7, 0 warnings in vm_page_writer.cpp; merges with main d189dfbbeb. The earlier test results stand (code
unchanged).

- 2026-12-24 15:28Z: #1779 rebased onto main db670ee098 by pr-watch (user decision), as one commit: a9de035b85 -> 3d89fccf1f, force-pushed with a lease. The changed lines are byte-identical; the patch-id differs because main's 0750cfa904 (vm: refused swap pages are no failed writes) added "&& status != B_SWAP_PAGE_REFUSED" to the same condition. Checked by nvmm-audit (own git replay, bedac6aed0): a refused page is no error for the new return value either, as 0750cfa904 intends; main without #1779 also returns B_OK for it. No rerun: the tested behavior (return the first real write error) is unchanged, and no test touched the refused path on either base. Approvals of 12akakor and KevinAdams05 need renewing.

## MERGED 2026-12-24 as 656e11cb (rebased head 3d89fccf1f, approved by KevinAdams05, merged by KevinAdams05 17:06 UTC).
