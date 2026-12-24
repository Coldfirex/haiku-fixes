# port-mutex-spin: air/OS mutex spin (72d400ef13, airos-works/haiku#96) + timed-wait fix (mutex part of a562571ad0, #168)

Claimed by perf-scaling (4b00da), IN-PROGRESS "Ports of air/OS kernel scaling fixes" (USER 2026-12-23: port all three).
Branch port-mutex-spin (on origin/main): 889101195c (author jmgasper, 2026-11-13) + af473c867f (author jmgasper, 2026-11-24).
Test copy port-mutex-spin-3596 = 4e920a21cf + the same two commits (373dcafa2b), diff identical.

## What changes and where

- Only kernels built WITHOUT KDEBUG (KDEBUG_LEVEL 1 or 0). RenkuOS builds only its arm64 nightlies at level 1
  (43e0857fbc); x86 nightlies are level 2 and keep the old mutex, so on x86 the port changes nothing until they move.
- The port as is, except: cpu_ent has no `capacity` field in RenkuOS, so running_thread_id goes at the end of cpu_ent.
- The second commit is only the mutex_wait() hunk of a562571ad0 (two holders after a timed wait raced an unlock). Its
  rw_lock_destroy() part is not taken: RenkuOS fixed that its own way (3478475dfe); its scheduler/port parts are separate bugs.
- Not taken: air/OS efabfee08d (2026-12-24, rw_lock hand-off removal), a separate new change, not a fix of this code.

## Tests

### VBox, x86_64, 2 vCPUs, whole haiku package at KDEBUG_LEVEL 1 (2026-12-24)
Base = 4e920a21cf, fix = 373dcafa2b, both full `jam haiku.hpkg` with HAIKU_KDEBUG_LEVEL = 1 (no other package on the
system ships kernel add-ons, checked), host snapshot, each package installed + reboot, kernel md5 checked
(base ad284897, fix 5167788b), snapshot restored + deleted after. evidence/vbox-2cpu-kdl1-ab.txt, bench evidence/mtxbench.c.

| mtxbench (5 s, mean of 3) | base | fix |
|---|---|---|
| fault 1 thread (MiB/s) | 409 | 410 |
| fault 2 threads | 42 | 482 |
| fault 4 threads | 51 | 473 |
| stat 4 threads (ops/s) | 469k | 522k |
| area create/delete 2 threads | 9.9k | 15.4k |
| area 4 threads | 12.0k | 12.1k |
| port create/delete 2 threads | 8.0k | 66k (36k-87k) |
| port 4 threads | 9.9k | 8.1k |

stress-ng mmap vm fork malloc pthread fstat dir dentry sem mutex, 2 workers, 60 s, --verify: all passed on both;
no panic/assert in either syslog. pthread 2791 -> 3665 bogo ops/s, dentry 791 -> 1144, dir 176 -> 224.
4-thread area/port stay flat: those are rw_lock-bound (what efabfee08d addresses).

### To do
- 8 CPUs (Proxmox VM with 8 cores under own snapshot) and the laptop (8 CPUs, real hardware), level-1 packages.
- 32-bit (VM 109): x86_gcc2 hybrid haiku package at level 1, base + fix.
- Soak (team creation/exit, fork, VM pressure), as #96 found a mutex_destroy() use-after-free in team exit.
- Completeness review, REVIEW.md pass, dupcheck, PR.md with revert plan.
