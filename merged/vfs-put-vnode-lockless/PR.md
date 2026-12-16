# vfs: drop a vnode reference without locks while others remain

Every `put_vnode()` read-locked `sVnodeLock` and locked the vnode, though only the last reference (1 -> 0) needs either. `stat()`, `open()` and every path lookup take and drop references to the root, the cwd and each directory on the path, so on a multi-core machine they queued on the per-vnode lock: `stat()` at 8 threads ran at a fifth of its single-thread rate.

`get_vnode()` already takes a further reference with a lockless compare-and-swap. Now `dec_vnode_ref_count()` drops one the same way while the count is above 1, and falls back to the locked path for the last one. `fs_unmount()` now adjusts the counts it changes with `atomic_add()` and reads them with `atomic_get()`, as `get_mount()` does for the root's count, because a count above 0 may change concurrently. Its busy check is unaffected: under the write lock nobody can take a new reference.

What I am unsure about: nothing specific, but `fs_unmount()` deserves a second pair of eyes: it reads and adjusts counts under the `sVnodeLock` write lock, which no longer keeps a count above 0 still.

## Found by / Standard / Other systems

- Found by: a scaling benchmark (scal, 31 microbenchmarks at 1/2/4/8 threads and processes) run on an i7-7700HQ; `stat` collapsed from 906k/s at 1 worker to 180k/s at 8.
- Standard: none (POSIX says nothing about scalability).
- FreeBSD drops a vnode use count without the interlock unless it is the last (`vrele()` -> `refcount_release_if_not_last()`, `vput_final()` only for the last). Linux does the same for dentries with `lockref_put_return()` / `lockref_put_or_lock()` in `dput()`: the lock is taken only when the count would reach 0.

## Revert plan

Revert 4513f32128 (one file, `src/system/kernel/fs/vfs.cpp`). Nothing depends on it. A revert restores the locked path for every drop; no on-disk or ABI effect.

## How this was tested

Benchmark (laptop i7-7700HQ, 4 cores / 8 threads, RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number, i.e. Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18) with only the kernel replaced, total ops/s at 8 workers, main -> patched):

| Test | threads | processes |
|---|---|---|
| stat() of own file | 162k -> 825k | 163k -> 850k |
| stat() of one shared path | 163k -> 1063k | |
| open()/close() | 153k -> 154k (fd table lock, separate) | 209k -> 744k |
| is_computer_on() syscall (control) | 61.1M -> 61.3M | |

Single-worker rates unchanged within noise.

Stress (x86_64 VM, 2 vCPUs, kernel with this patch and the low-resource-state one): a 4 GB scratch disk formatted BFS, 8 threads doing stat/open/create/rename/unlink/mkdir/readdir on a 64x16 tree, 40 cycles of: a plain unmount while busy (must fail), clean unmount, remount, `checkfs` every 5th cycle; then a 60 s walk, then a 20-minute 16-thread soak (50.3 million operations), clean unmount and `checkfs`: 0 unexpected errors, no panic, `checkfs` clean. The stock kernel ran the same 10-cycle control first, also clean.

32-bit: x86 gcc2 hybrid VM (2 vCPUs, RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, i.e. Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 1) with only `kernel_x86` replaced by a gcc2 build of main plus this patch and the low-resource-state one): built without warnings; the same stress, 40 cycles plus the 20-minute 16-thread soak (55.1 million operations), 0 unexpected errors, `checkfs` clean, no panic. At 2 workers, stock -> patched: `stat()` 147k -> 579k, shared-path `stat()` 292k -> 946k, `pread()` 244k -> 1967k.

Retest after the review fix (4513f32128, with the #1312 fix in the same kernel): laptop, `stat()` at 8 workers 878k (threads) / 893k (processes), as before. x86_64 VM and x86 gcc2 VM: the same 40-cycle stress plus a 10-minute 16-thread soak (27.1 and 24.5 million operations), 0 unexpected errors, `checkfs` clean, no panic.

## Known limits

- Forced unmount under load was left out of the A/B: it panics the stock kernel too (`acquire_vnode(): node wasn't used!` from the vnode undertaker while BFS writes back), a separate bug.
- `open()`/`close()` from threads of one team still collapse, on the team's fd table lock; not addressed here.

Assisted-by: Claude Opus 5.5
