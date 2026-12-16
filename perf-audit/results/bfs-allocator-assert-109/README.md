# BFS allocator assertion under file load, VM 109 (x86_gcc2), 2026-12-16

`PANIC: ASSERT FAILED BlockAllocator.cpp:484: !fLargestValid || start + length <= fLargestStart || start > fLargestStart`
in AllocationGroup::Free(), from bfs_remove_vnode() in the vnode undertaker, about 10 minutes into `load.sh`
(stress-ng revio + filerace on /boot and on a 4 GiB scratch BFS, plus copies and syncs).

Build: nightly 2732 with branch perf-pw5 plus diagnostic lines in vm_page_writer.cpp (kernel f32d1c62, bfs 18d15b6c).
The only BFS change in it is put_vnode_async() in the I/O finished hook. Second run below: BFS without that change panics too.

## What the memory showed (kdl-memory.txt)
Freed run: group 13, start 0, length 65535. Group 13 at that moment: fNumBits 65536, fFirstFree 0,
**fFreeBits 65598** (more than the group has; 63 before this Free() added its 65535), fLargestStart 0, **fLargestLength 0, fLargestValid true**.

## How that state comes about (from the code)
1. fFreeBits is too high. Nothing restores the group's counters when a transaction is aborted (TODO in Allocate()/Free());
   a Free() that is undone leaves its blocks counted as free. (Second run: aborts do come before it, see below.)
2. The group is completely full, but IsFull() is false because of 1, so AllocateBlocks() scans it. It finds nothing:
   currentLength 0 > groupLargestLength -1 at the end of the scan stores a "largest range" of start 0, length 0 as valid.
3. The next Free() of a run that begins at block 0 of that group fails the assertion (0 + length <= 0 and 0 > 0 are both false).

Corrects hf TODO.md "used-blocks count drifts after aborted transactions", which called the drift harmless.

Also in the log, for whoever works on the indices: 33 "value not found in fragments"/"inode at N requested!" lines
(one asks for inode 0x10041c000040107), and about 3300 "Could not find value in index".
short-writes.txt: the diagnostic lines for page-writer-failed-writes (unrelated to the crash).

## Second run: only PR 1 (0bdd0f3517) on 2732, BFS unmodified except for log lines (diag-log-lines.diff)
Kernel b66b75a5, bfs ee7c6f12, proven loaded. Same load, same panic, same stack, again a run at block 0 of length 65535, volume 7 (scratch), group 11.
- Before it, on that volume, group 11 was logged 7 times as "is full, but counts 73 free". At the panic fFreeBits was 65608 = 65535 + 73, with fLargestStart 0, fLargestLength 0, valid.
- Six groups of the volume were off like this, by 4 to 145 blocks (full-groups.txt).
- 554,460 transactions were aborted before the panic: 526,435 on volume 7 (526,301 of them logged with "sub 1"), 28,025 on volume 3.
  Not shown: which abort left which group wrong, and which operations abort that often.

## The unmodified nightly (kernel 5106ec28, bfs aa58bc87)
No panic; stopped after about 10 minutes as hung, which is not shown (see the correction below); it was busy in the page writer (1.9 million "is busy!" lines), which page-writer-unwritable-rest fixes. It printed
7 "not found in fragments" and 4 "inode at N requested!" lines, so those are in stock too.

## Third panic: full soak of perf-pw5 (kernel b3ceca5d, bfs 18d15b6c, unmodified BFS allocator)
In the third phase (hdd), about 10 to 15 minutes after the start, same assertion and stack; this time a run of 3892 blocks at block 0 of group 27.
So 3 of 3 runs with a kernel that has PR 1 ended in this panic today.

## Correction (11:10): did the unmodified nightly hang?
Not shown. My watchdog called it a hang because SSH gave no answer for minutes, and the same watchdog later stopped a run that was still writing.
What its log does show: one vnode (3:6363502) was reported busy from line 19,939 to the last of 1,912,485 "is busy!" lines, while others
(7:1573031 for example) were reported up to line 1,892,234 and then no more, so part of the system may still have advanced.
So: the nightly was unusable for minutes and did not panic in that time. It does not say whether it would have recovered.

## First run with bfs-abort-group-counters b5adc59911 (kernel 427fe00f, bfs e7f010e1)
About 15 minutes, 394,767 aborts, 0 "full, but counts N free" lines, no panic; stopped by the same watchdog. Without the fix the first such line came
after 350,560 aborts. Repeat for 60 minutes running, with a watchdog that looks at disk writes and log growth from the host.

## Second run with b5adc59911 (kernel a8768d22, bfs e81ae373): stopped by another bug
After about 8 minutes of load (26 GB written) the system deadlocked: the I/O notifier freed a vnode and waited for the journal
(vfs-notifier-vnode-free/evidence/deadlock-109-2026-12-16.txt, not from this fix). Until then 0 full-group lines, no panic. Not a result for or
against the fix. The next run needs vfs-notifier-vnode-free in the kernel and bfs.
