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

## Review findings and the second commit (2026-12-25)
renkuos-code-reviewer agent and /code-review (medium) both found: B_KILL_CAN_INTERRUPT wakes only for KILL_SIGNALS
(SIGKILL, SIGKILLTHR). A pending SIGINT/SIGTERM with the default action is not one (the team ends only in
handle_signals() on the way back to userland; no Linux-style promotion to SIGKILL at send time), so with the port
alone Ctrl-C cannot stop a large growing ftruncate() on a slow disk (BFS holds its transaction meanwhile). R5OS and
air/OS have the same gap. User chose (2026-12-25) the bounded wait: commit 99bd9a564f "file_cache: a fatal signal
stops the zeros of ftruncate() again" (own, not ported): zero-fill waits WaitIfOverQuota in 100 ms steps
(B_KILL_CAN_INTERRUPT | B_RELATIVE_TIMEOUT) and returns B_INTERRUPTED when new is_fatal_signal_pending() (signal.cpp,
same default actions as handle_signals()) says a signal will end the team. Second /code-review point (stop and
debugger signals wait until the fill ends) matches Linux killable waits: Known limit.
The VM 108 soak of the port alone was stopped before it ran (rolled back, snapshot deleted, released).

## 3-way test x86_64 (VM 108, tn3-108.sh, own snapshot, rolled back; main e8a96502, port 4e2126db, fix 381f5910)
- truncintr 2 x 30 s on BFS and FAT: main EINTR (BFS 14/0, FAT 1896/2071); port 0; fix 0.
- truncsigint (one growing ftruncate() to 16 GiB on BFS, caught 500 us timer, dirty writer, SIGINT with the default
  action after 3 s): port 94.6 s and 107.3 s until the program ended (signal 2); fix 0.28 s and 0.56 s. main: not
  measurable, the ftruncate() already failed with EINTR before the SIGINT (exit 4). FAT probe (3900 MiB) INVALID in
  all three (exit 5 = another error at once; scratch disk likely smaller), rerun with a smaller size.
- stress-ng revio 3 x 20 s on BFS and FAT: main "ftruncate failed" 6/6 runs; port 0/6; fix 0/6.
- checkfs /boot exit 0 before each kernel; no panic/assert.

## 3-way test 32-bit (VM 109 x86_gcc2, spinning disk, 2 vCPUs, tn3-109.sh, own snapshot, rolled back; main 4f78e4b8, port 895cfe35, fix 9487d068)
- truncintr 2 x 30 s on BFS and FAT: main EINTR (BFS 16/12, FAT 470/513 with 7-15 grows); port 0; fix 0.
- truncsigint 16 GiB on BFS: main 0.14 s (2nd run failed with EINTR first, exit 4); port 33.0 s and 32.4 s; fix
  5.28 s and 0.50 s. FAT probe 3900 MiB invalid again (exit 5 in all, old size).
- stress-ng revio 3 x 20 s on BFS and FAT: main "ftruncate failed" in 4/6 runs; port 0/6; fix 0/6.
- checkfs /boot exit 0 before each kernel; no panic/assert.
OPEN: the 5.28 s fix run. The quota wait looks every 100 ms, so the time comes from another wait on the zero-fill
path that a fatal signal does not end (candidates: vm_page_reserve_pages() under memory pressure, an in-flight disk
write on the spinning disk). Find out before the PR (the x86_64 soak measures SIGINT 4 more times).

## Soak x86_64 (VM 108, tns-108.sh, own snapshot, rolled back; final fix kernel 28a2e568, TEST ONLY + #2056 FAT fix)
Run 1 (FAT module from main) panicked in FAT extendfile -> vn_fsync_buf -> file_cache_disable (= the #2056 bug,
not this fix); the soak then counts nothing. Run 2 with #2056 cherry-picked into the test build (tns-test 30f2fe3d7d):
4 x 12 min revio 2 + hdd + fallocate + dentry 2 + iomix on BFS and revio 2 + hdd + fallocate + dentry on FAT at once,
vm 2 x 60%, --verify; truncintr 30 s and truncsigint after each part. All parts rc 0: BFS 6/6, FAT 4/4, vm 2/2 passed;
truncintr 0 EINTR in all 8; truncsigint 8 GiB on BFS: 1.75, 1.61, 0.68, 0.35 s. checkfs /boot exit 0 before and after.
No panic. FAT truncsigint 900 MiB finished within the 3 s (exit 0): FAT Ctrl-C still not measured (needs ~3 GiB).
OPEN: part 4 FAT dentry logged "1 files did not contain the expected graycode check data" (8 bytes read back from a
new file had the wrong value) although the stressor counted as passed. First sighting in hf (many FAT dentry --verify
runs before were clean). Not obviously this fix (dentry files are written with a buffer). Repro A/B queued on VM 108
(dgc-108.sh): main + #2056 vs main + #2056 + truncate-no-eintr, 4 x 6 min of the same FAT load each, err: lines kept.

## 2026-12-26: ON HOLD until #1772 is merged
Review: my own open PR #1772 changes the same quota wait in do_cache_io() and already fixes the EINTR. "RenkuOS PRs: none" above was wrong.
Only the check for fatal signals (Ctrl-C) is new here. It runs only after a wait timed out (100 ms), so a fill made of short waits can still
miss Ctrl-C; it has to run after B_OK too. After #1772: measure Ctrl-C with it, and send the check as a small follow-up only if it is needed.

## 2026-12-29: follow-up to #1772 is needed (hold lifted, branch file-cache-fill-fatal-signal)
Measured on a VirtualBox VM (x86_64), ftruncate() to 8 GiB on BFS while another program writes, SIGINT (default action) after 3 s, time until
the program ended:

| kernel | whole fill | Ctrl-C | Ctrl-C with a caught 500 us timer |
|---|---|---|---|
| hrev60072+4281 (before #1772) | 59 s | 0.05-0.09 s (4 runs) | not reached, ftruncate() failed with EINTR first (2 of 2) |
| the same + #1772 | 32.5 s | 22.75, 22.84, 25.87, 24.40 s | 26.35, 35.66 s |

So #1772 fixed the EINTR, but a large fill no longer ends on Ctrl-C. Cause: a pending SIGINT isn't a kill signal, so the kill-only quota wait
ignores it, and after the first second the fill doesn't wait at all.
Fix: do_cache_io() checks is_fatal_signal_pending() before each 128 KiB chunk of a fill without a buffer, not only after a timed out wait.
The older "main" numbers for truncsigint above mostly measured the EINTR, not Ctrl-C; the test program now says "NOT REACHED" in that case.
Duplicate check 2026-12-29: no open RenkuOS PR or issue; upstream Haiku and air/OS still have the interruptible wait (Ctrl-C works there).
Running: #1772 alone against #1772 + fix, x86_64, BFS and FAT, SIGINT, SIGTERM and kill -9. Then 32-bit, reviews, draft PR.
