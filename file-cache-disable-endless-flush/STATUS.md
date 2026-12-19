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
