# BFS allocator assertion under file load, VM 109 (x86_gcc2), 2026-12-16

`PANIC: ASSERT FAILED BlockAllocator.cpp:484: !fLargestValid || start + length <= fLargestStart || start > fLargestStart`
in AllocationGroup::Free(), from bfs_remove_vnode() in the vnode undertaker, about 10 minutes into `load.sh`
(stress-ng revio + filerace on /boot and on a 4 GiB scratch BFS, plus copies and syncs).

Build: nightly 2732 with branch perf-pw5 plus diagnostic lines in vm_page_writer.cpp (kernel f32d1c62, bfs 18d15b6c).
The only BFS change in it is put_vnode_async() in the I/O finished hook. Not yet known whether the unmodified nightly does it too.

## What the memory showed (kdl-memory.txt)
Freed run: group 13, start 0, length 65535. Group 13 at that moment: fNumBits 65536, fFirstFree 0,
**fFreeBits 65598** (more than the group has; 63 before this Free() added its 65535), fLargestStart 0, **fLargestLength 0, fLargestValid true**.

## How that state comes about (from the code)
1. fFreeBits is too high. Nothing restores the group's counters when a transaction is aborted (TODO in Allocate()/Free());
   a Free() that is undone leaves its blocks counted as free. That this is the source here is likely, not shown.
2. The group is completely full, but IsFull() is false because of 1, so AllocateBlocks() scans it. It finds nothing:
   currentLength 0 > groupLargestLength -1 at the end of the scan stores a "largest range" of start 0, length 0 as valid.
3. The next Free() of a run that begins at block 0 of that group fails the assertion (0 + length <= 0 and 0 > 0 are both false).

Corrects hf TODO.md "used-blocks count drifts after aborted transactions", which called the drift harmless.

Also in the log, for whoever works on the indices: 33 "value not found in fragments"/"inode at N requested!" lines
(one asks for inode 0x10041c000040107), and about 3300 "Could not find value in index".
short-writes.txt: the diagnostic lines for page-writer-failed-writes (unrelated to the crash).
