# After one failed read of a metadata block, the volume can never be unmounted

Status: cause proven 2026-12-17 (perf-scaling), fix written (block-cache-failed-read 51f0ca1ca2 on main 535b0729ea), test running.

## What happened
VM 109 (x86_gcc2). evidence/trunc-big.sh: a BFS volume in an image file that is cut while four processes write to the volume. unmount
hangs in round 3, with kernel 3bfce31b (main 535b0729ea + three page writer/vnode patches) and with 4d36da4a (the same +
block-cache-failed-write-lock, abc27afeb7). Kernel debugger (evidence/kdl-109-unmount.txt): unmount waits in block_cache_delete() for
"cache block busy_reading"; the cache says busy_reading 116, busy_writing 0, 87 blocks, all unused. Nothing is being read.

## Cause
get_cached_block() marks the block as being read, which also counts it in the cache. If read_pos() fails, it removes the block and returns
without unmarking it. The count stays above 0, so unmount waits forever. Threads waiting for that block are not woken either.
Any disk with one unreadable metadata block should have this, not only a cut image file (not tested).

## Fix
Unmark the block before looking at the result of the read. Its waiters wait only once and don't look at the block again: after a failed
read it has been freed. Found by alan-be in review of the first version, which had that use after free; a failed prefetch has it in main
(from reading). get_cached_block() is the only caller and looks the block up again.

## Duplicates
RenkuOS PRs searched 2026-12-17 (block_cache, busy_reading): none. Haiku master has the same code (read 2026-12-17).
Same code in air/OS 682b626136 and Haiku 972e82ff76; R5OS main 13fe5b7876 has it in both of its kernel trees (read 2026-12-17). Not the same as fuzz/bfs/block-cache-failed-write-lock (alan-be, failed writes).

## To do
Several threads waiting for one block whose read fails (test kernel with a delay). Test with the fix (running, 32-bit), x86_64, a disk with one unreadable block with and without it, soak, REVIEW.md, PR.md.

## Result, 32-bit, 2026-12-17
VM 109, trunc-big.sh, 10 rounds: kernel 38e9d12c (3bfce31b's source + this fix 51f0ca1ca2, without abc27afeb7): 10 of 10 rounds done, every
unmount finished, checkfs -c of the outer volume exit 0, 0/0/0 (evidence/trunc-big-109-fixed.txt). Without the fix: hang in round 3 of
two runs (3bfce31b, 4d36da4a). No thread was seen waiting for a block whose read failed, so that path is not tested by this.

## Result, x86_64, 2026-12-17 (run and reported by alan-be)
VM 108, trunc-big.sh, 10 rounds a run, main 535b0729ea + the three page writer fixes. Without this fix (8ff45a1e): stuck in round 3 in 2 of
2 runs. With it (4facbc39): 10 of 10 rounds in 3 of 3 runs, checkfs -c exit 0, 0/0/0. The busy_reading count itself was read only
on 32-bit. Evidence: fuzz/bfs/block-cache-failed-write-lock/failed-read-x86_64.txt
Soak, x86_64, 2026-12-17: part of the kernel f6243f7a that passed 30 minutes of soak and 60 minutes of load on VM 108, see
page-writer-failed-writes/evidence/soak-load-108-x86_64-2026-12-17.txt. No read failed there, so it only shows that normal use still works.

## Threads waiting for a block whose read fails, x86_64, 2026-12-17
VM 108, main cd6dde9dff + a test-only delay of 0.5 s after a failed read (evidence/delay-after-failed-read-test-only.patch), evidence/waiters.sh:
a 200 MB image with a directory of 20000 names, mounted cold, one name looked up, the image cut to 2 MB, then 8 lookups in the same B+tree
block at once. With the fix (kernel da56465b): 3 of 3 rounds, 8 of 8 lookups came back with "General system error", 8 failed reads, all of
block 65288, so the waiters each read it again in turn; the image volume unmounted every time; checkfs -c 0/0/0. Without (6a72ae03): 1 of 8
came back, 7 hang, unmount "busy". Output: evidence/waiters-108-x86_64.txt (first try without: evidence lost to a scratch disk left mounted).
The outer test volume did not unmount at the end: a mounted image file stays registered as a file disk; plain 2732 does the same
(checked on VM 108 with an image that never failed), so not this fix.

32-bit, VM 109, the same test: with the fix (kernel 74b56f96) 3 of 3 rounds, 8 of 8 lookups back with an error, block 65288 read 8 times,
unmount ok, checkfs -c 0/0/0, /boot 0/0; without (ba0d2799) 1 of 8 back, unmount busy. Output: evidence/waiters-109-x86.txt

## Side finding, 2026-12-17: BFS panics when one block cannot be written
First try of a bad-sector test on VM 108: the disk failed every read of one 512-byte sector. Creating files there panicked
("no space in log after sync (8 for 1020 blocks)" in Journal::_WriteTransactionToLog() from bfs_create()). The block cache could not write
blocks 65287-65288 back ("I/O error"; nvme_disk must read the 4 KiB sector first, and that read fails), so the log never empties. That is
the failed-write and journal area (nvmm-audit, headless-boot), told to both. Not caused by this fix as far as can be read: it changes only
the bookkeeping of failed reads. Output: evidence/journal-panic-bad-sector-108-x86_64.txt

- 2026-12-17: block-cache-failed-read.patch is now the version on main 4015550761 (stack, in this order: page-writer-unwritable-rest, vfs-notifier-vnode-free,
  page-writer-failed-writes, block-cache-failed-read; each applies on top of the ones before). Content unchanged from the commits soaked
  today on 635ffd7496 (VM 108 kernel a75ae6c3, laptop) and 09aa9c9e4f (VM 109, kernel 9efd8f98).

## One unreadable sector on a real driver path, x86_64, 2026-12-17
VM 108, main 3b4ee74337 (has #1513), nvme_disk 987e2cab from that main. Second NVMe disk via QEMU blkdebug (evidence/blkdebug-setup.txt):
every read of BFS block 65288 fails with EIO in nvme_disk. Contents made beforehand by evidence/prepimg.sh, then evidence/badsector.sh:
8 lookups at once in that B+tree block, no test delay. With the fix (kernel 4664ecc9): 3 of 3 rounds, 8 of 8 lookups came back within
2 s with an error, 4 of 4 names in other blocks found, unmount fine; checkfs -c /boot 0/0. Without (78e65552): 6 of 8 came back,
2 still hanging after 60 s, unmount did not finish within 30 s. Output: evidence/badsector-108-x86_64.txt
After a rollback the VM once hung at the empty desktop (no network); restarted, fine since. Not known why; noted in case it repeats.
Still to do: laptop (USB disk, real hardware), then the PR.

## REVIEW.md check, 2026-12-17
- Size: 25 changed lines (13+, 12-), one file, one subsystem. Trailers present, no code from elsewhere, no new files, all lines within 80 columns.
- Main moved to f975fabb3d: block_cache.cpp unchanged since 4015550761, and the commit merges cleanly (git merge-tree). Rebase before submitting.
- Callers: wait_for_busy_reading_block() has one caller, get_cached_block(), which goes to "retry" and looks the block up again,
  so waiting only once is enough. A wake-up for another block (busy_reading_count reaching 0) only means one more lookup and wait.
  wait_for_busy_reading_blocks() (unmount) still loops on the count, and now sees it reach 0.
- Lock and order: mark_block_unbusy_reading() runs with the cache write-locked, before RemoveBlock(), so waiters woken by NotifyAll()
  get the lock only after the block is out of the hash and freed, and do not find it. The prefetch error path does the same
  (_RemoveAllocated(): unbusy first, then remove), so the order matches code that is already there.
- Left as it is: errno is read after RemoveBlock() and the trace, as before this change.
- Sections 3 and 4: kernel block cache = high risk: real hardware (laptop run still to do), stress run (VM soaks of the stack with this
  commit, both architectures, and the FAT soak running now), revert plan in PR.md (one commit, plain revert).
- Section 9: error path (that is the change), lock order and freed memory: see above; no allocation, no on-disk value, no ABI change.

Submitted 2026-12-17 as https://github.com/RenkuOS/Source/pull/1592 (head b07d941511 on main f975fabb3d, the same commit as 37fbed2e4b by range-diff). Real hardware: the identical commit (f8c5723124) was in the #1572 laptop build (kernel a75ae6c3), soak on the USB disk clean.

## 2026-12-19: the wait-loop use-after-free reproduced WITHOUT this commit (VM 109, x86 gcc2)
Full FAT soak (fatsoak-remote.sh, 6 x 600 s) of a stack WITHOUT #1592: main 1bc93cc89c + #1615 + #1657 + block cache v2 + the FAT
fixes + #1686. In phase "meta" (dentry/rename/unlink/dir on FAT + /boot) the FAT stress-ng never ended: thread 3401 (dentry) in
dosfs_walk -> msdosfs_lookup_ino -> bread -> getblkx -> block_cache_get_writable -> get_cached_block -> ConditionVariableEntry::Wait
("cache block busy_reading"). KDL: block_cache 0x80cf5b00 (the FAT volume, 8388608 x 512): busy_reading 0, no waiters, 1 block, 0 busy.
The block on 3401's stack, cached_block 0x828bdf80: every field 0xdeadbeef (freed); block 7692472 not in the cache. No read error and no
prefetch error in the syslog: the block was read in, unbusied (waking 3401), put and freed before 3401 got the lock back; 3401's
while (block->busy_reading) then read freed memory (0xdeadbeef has the bit set) and went back to sleep, never woken on the idle volume.
That is the first hunk of this commit (wait once, the caller looks up again). Upstream Haiku made the same two changes on 2026-12-18:
d15e207af7 "kernel/cache: wait_for_busy_reading_block can't loop." and e59d7b8efa "kernel/cache: Mark blocks unbusy reading even on failures."
Evidence: evidence/hang-without-fix-109-2026-12-19-{kdl,soak}.txt. The FAT test stacks now include this commit.
