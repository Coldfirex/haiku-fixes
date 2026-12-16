# BFS fixes: submission plan (draft for review)

Goal: land the BFS work without destabilizing anyone's system. BFS is the
boot file system; a regression in the journal or allocator damages disks.

## Principles

- One bug per Gerrit change, independently revertable. Never mix in
  instrumentation (bfs-15585-stalls has "investigation only" commits) or
  the fault-injection ioctl.
- Order by risk: smallest, most local, most clearly-correct first. Each
  later change rebases onto what has landed.
- Each change carries its own evidence: a reproducer that fails on stock,
  passes with the change, plus "no change in normal operation" runs (crash
  campaigns, soaks) on x86_64 and x86 (32-bit).
- Leave time between changes so nightly users exercise each one before
  the next lands. Behaviour changes (fsync cost) go in with numbers in the
  commit message.
- Keep the diff in the style of the surrounding code; no refactors riding
  along.

## 2026-12-16: the case is proven, and the order stays

alan-be's hard reset test (fuzz/bfs/foreign-data-in-file/reuse.pl, VM 108, x86_64, same kernel): stock BFS put
another file's data into 52 of 60 old, synced files in 8 of 8 rounds; with the fsync series (first 8 commits of
bfs-journal-ioerror-1448 = local branch bfs-no-early-block-reuse, 82eeddafa0) 0 of 60 in 8 of 8, with similar
amounts written. checkfs finds nothing in either case. The user agreed to my recommendation to submit this ahead of the #1448 unplug
fixes. (1) below and the log full/wrap part of (2) are merged. What is left, as separate PRs in this order:

A. bfs-journal-replay-races. Left: flush cost, fresh soak/crash run on current main, PR text.
B. bfs-log-flush-before-start. Left: the same.
C. fsync + deferred frees + batch allocations + gating + busy metadata blocks (the data loss fix). Needs A and B
   first: without them fsync corrupted volumes in the 2026-12-01 crash campaigns. Left: rebase on the replacement of
   #1495, reuse.pl on 32-bit, flush cost, soak, PR text that says fsync() gets slower (about 100 ms on a USB hard
   disk, 0.4 ms before, when it did not make the data durable).
The USB test disk is not attached to the laptop (2026-12-16 15:58), so the flush cost cannot be measured yet.

## Proposed order

1. **Index errors at ENOSPC** (bfs-index-enospc). Local error handling in
   six call sites, no format or journal changes. Fixes corruption that
   stock hits in every full-disk soak. Needs: rebase onto plain upstream
   (it does not depend on the fsync series), 60 min soaks on both arches.

2. **fsync durability, core** (first part of bfs-fsync-durable): fsync
   writes the log; flush ordering; races; log full/wrap. Real data-loss
   fix with a clear reproducer. Possibly split further for review:
   (a) fsync -> FlushLog + flush ordering, (b) log full/wrap boundary fix,
   (c) races.

3. **Deferred frees + batch allocations + fsync gating** (rest of
   bfs-fsync-durable). Larger allocator change; needed for crash safety of
   frees and for fsync cost. Lands only after (2) has been out for a while.

4. **Journal I/O error handling** (bfs-journal-ioerror). Depends on (3)
   for its safety argument (data write-back after failure). Rare path, so
   low exposure, but it touches unmount and InodeAllocator.

5. **#15585 stalls** (bfs-15585-stalls, without instrumentation). Changes
   when and where write-back happens; biggest behaviour change, possibly
   touches the kernel block cache. Last, after everything else is stable.

Separately, not BFS changes:
- VFS common_unlink() frees the parent dir: question for upstream first
  (draft in upstream-notes/), no patch until they answer.
- XHCI hang, ordered data mode: own tickets/designs later.

## Open questions for you

- Split (2) as above, or one series on Gerrit with dependent changes?
- Who to ask for review (BFS/journal: waddlesplash/axeld history)?
- Should the fsync gating (no log write for nodes without open fds) be
  its own change with the VFS question attached?
