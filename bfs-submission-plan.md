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
