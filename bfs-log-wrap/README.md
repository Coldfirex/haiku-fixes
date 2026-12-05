bfs: fix log entries that fill the log or end at its end

Two journal bugs, rare with large log entries but frequent with small ones
(fsync, or a sync after every change):
- An entry could fill the log exactly; log end == log start then means
  "empty": a crash replays nothing and later entries overwrite pending ones.
  Always keep one block free.
- An entry ending exactly at the end of the log stored log_end == log size.
  ReplayLog() wraps to 0 and never meets it, so after a crash it replays stale
  entries until a run array fails the check, and mounts read-only. Store it
  modulo the log size; compare modulo in ReplayLog() for disks written before.
Also fixes ReplayLog() setting the log start through the wrong byte order
macro.

Split out of the fsync series (59f35c596); applies alone on main.

Test: bfs_log_wrap_test.sh <bfs_shell> (32 MB volume, 512 block log; 1500x
touch/mkdir + sync; after each sync reads log_start/log_end from the
superblock on disk). Laptop, x86_64, bfs_shell built at RenkuOS main:
- main: FAIL 3/3 (after sync 1113: log_start 512, log_end 512, log size 512)
- with the fix: PASS 3/3 (1500 syncs, 24 wraps)
Crash campaigns (kernel; VM 109 x86, VM 108 x86_64; checkfs only, since
without the fsync series no BFS keeps fsync()ed data), against stock main as
baseline, see evidence-campaigns.txt:
- normal: 20/20 crashes clean on both, same as stock.
- near-full (64 MB free): every variant, stock included, corrupts within the
  first two crashes. That is stock behaviour (freed blocks are reused before
  the freeing transaction is in the log; fixed later in the fsync series,
  fcbafad80), not caused by this change.
Upstream Haiku has the same bugs.
