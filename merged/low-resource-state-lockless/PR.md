# kernel: read the low resource state without the lock while it is fresh

`low_resource_state()` locked the global recursive lock `sLowResourceLock` on every call, only to find, almost always, that the state measured less than 0.5 s ago was still fresh. The file cache asks it on every read and write (`do_cache_io()` reserves pages up front through `reserve_pages()`), so every cached read on the system queued on that one lock: `pread()` of a cached file at 8 threads ran at a fifth of its single-thread rate.

Now the lock is taken only when the state is due to be measured again, and the check is repeated under it. Reading the states without the lock is what `call_handlers()` already does: each is a single `int32` that `compute_state()` overwrites with its final value, so a reader sees the old or the new measurement. `sLastMeasurement` is read and written atomically, which matters on 32-bit, where a 64-bit load could tear. `compute_state()` stores it after the states it measured, so a reader that finds it fresh without the lock also finds those states, and a reader that comes during a measurement still waits for it on the lock, as before.

What I am unsure about: nothing specific. Open #1115 and #1117 change `low_resource()` in the same file (an `atomic_or()` on `sLowResources`); this patch touches a different function, does not read `sLowResources` on the unlocked path, and applies cleanly on top of #1115.

## Found by / Standard / Other systems

- Found by: a scaling benchmark (scal: 31 microbenchmarks at 1/2/4/8 threads and processes) on an i7-7700HQ; `pread()` of a cached 4 KB block collapsed from 1.81M/s at 1 worker to 339k/s at 8, in threads and processes alike, i.e. on a global lock.
- Standard: none.
- Linux reads its memory pressure state without locks (`zone_watermark_ok()` reads per-zone counters; PSI state is per-CPU); FreeBSD's `vm_page_count_severe()` / `vm_page_count_min()` read counters without a lock. Neither takes a global lock per file read.

## Revert plan

Revert ba91f19382 (one file, `src/system/kernel/low_resource_manager.cpp`). Nothing depends on it; a revert brings back the lock on every call.

## How this was tested

Benchmark (laptop i7-7700HQ, 4 cores / 8 threads, RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number, i.e. Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18) with only the kernel replaced, total ops/s at 8 workers, main -> patched):

| Test | threads | processes |
|---|---|---|
| pread() 4 KB of an own cached file | 355k -> 6682k | 359k -> 6716k |
| is_computer_on() syscall (control) | 61.1M -> 61.7M | |

Single-worker rates unchanged within noise. With the vnode patch as well, the gains add up (pread 6.6M, stat 844k at 8 threads).

Stress: the kernel with this patch and the vnode-reference one went through a VFS stress on a scratch BFS disk (8 threads of stat/open/create/rename/unlink/mkdir/readdir, 40 unmount/remount cycles with `checkfs`, then a 20-minute 16-thread soak): x86_64 VM, 50.3 million operations; x86 gcc2 VM, 55.1 million operations; 0 unexpected errors, `checkfs` clean, no panic. 32-bit: built with gcc2 without warnings; on the 2-vCPU VM `pread()` at 2 workers went from 244k to 1967k.

Retest after the review fix (ba91f19382, with the #1311 fix in the same kernel): laptop, `pread()` at 8 workers 6.50M (threads) / 6.57M (processes), as before. x86_64 VM and x86 gcc2 VM: the 40-cycle VFS stress plus a 10-minute 16-thread soak (27.1 and 24.5 million operations), 0 unexpected errors, `checkfs` clean, no panic.

Low memory: `stress-ng --vm` holding about 90% of RAM for 60 s while `pread()` and `stat()` ran (laptop, x86_64 VM, x86 gcc2 VM): no failure, no panic. The low resource manager logged no state change in these runs, so the warning/critical states themselves were not reached.

## Known limits

- `pread()` of one shared file from many threads still collapses, on the page's busy flag and the cache lock (separate).

Assisted-by: Claude Opus 5.5
