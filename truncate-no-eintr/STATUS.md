# truncate-no-eintr: a caught signal no longer stops the zeros of ftruncate()

Owner perf-scaling. Branch truncate-no-eintr (3510910450, on main bec45c8f90). Port of R5OS 147522d066 (file cache
part only), chosen by the user 2026-12-25 over an own fix. Author R5 Operating System; Ported-from + MIT trailers.

## Cause
stress-ng revio: "ftruncate failed, errno=EINTR" at the end of runs (BFS and FAT). Growing a file fills the gap with
zeros through file_cache_write() with no buffer (BFS FillGapWithZeros, FAT fill_gap_with_zeros, ext2, NFSv4 page
padding). do_cache_io() waits in WaitIfOverQuota(..., B_CAN_INTERRUPT) while the modified-page queue is over quota,
so any caught signal (the stress-ng timer) aborts the fill and ftruncate() fails. Linux does not stop such a write
for a non-fatal signal. Fix: useBuffer ? B_CAN_INTERRUPT : B_KILL_CAN_INTERRUPT. Writes with a buffer unchanged.

## Checks before code
- RenkuOS PRs (open + merged): none. PR watcher: none.
- Upstream Haiku master: same wait, unfixed. air/OS: same wait with a timeout, still B_CAN_INTERRUPT.
- R5OS 147522d066 (2026-12-24) has the fix; ported. Comment reworded: FAT keeps the grown size when the fill
  fails, BFS takes it back through its aborted transaction.
- Peers: bfs-reset (#1718 changes bfs_write_stat, no overlap: BFS not changed), nvmm-audit (nothing in truncate).

## Testing
- 2026-12-25 VM 108 x86_64 (tne-108.sh; own snapshot, rolled back): kernel + bfs + fat from main (base 3df2fed6)
  and main + port (fix fbcb7a32), same bfs/fat. truncintr = growing ftruncate() to 64 MiB in a loop under a 500 us
  SIGALRM handler (no SA_RESTART) with a dirty writer filling the modified queue, 3 x 60 s each on BFS and FAT:
  - base: EINTR every run. BFS 178/100/88 EINTR (2505-3839 grows). FAT 1832/3236/3126 EINTR (only 38-108 grows).
  - fix: 0 EINTR in all 6 runs. BFS 2610-3418 grows, FAT 1297-1379 grows.
  stress-ng revio 2 x 20 s, 5 runs each on BFS and FAT:
  - base: "ftruncate failed" in 6 of 10 runs (FAT 5/5, BFS 1/5).
  - fix: 0 of 10, all revio passed.
  checkfs /boot exit 0 before each; no panic/assert lines.
- 2026-12-25 VM 109 32-bit x86_gcc2 (tne-109.sh; own snapshot, rolled back): kernel_x86 + bfs + fat built in the
  32-bit tree, base 61bd7ea2, fix 291ac071 (same bfs/fat). truncintr 3 x 60 s each:
  - base: BFS 129/107/0 EINTR; FAT 457/463/2887 EINTR with only 6-15 grows.
  - fix: 0 EINTR in all 6 runs; BFS 2810-3005 grows, FAT 707-764 grows.
  stress-ng revio 5 x 20 s each on BFS and FAT:
  - base: "ftruncate failed" in 4 of 10 runs (FAT 3/5, BFS 1/5).
  - fix: 0 of 10, all passed.
  checkfs /boot exit 0 before each; no panic/assert lines.
- Queued: x86_64 soak on VM 108 (tns-108.sh, fix only, 4 x 12 min revio/hdd/fallocate/dentry/iomix on BFS + FAT
  with vm pressure). Still to do: four-tool review, REVIEW.md, dupcheck, PR.md.
