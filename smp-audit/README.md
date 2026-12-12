# SMP / scheduler audit notes (2026-12-12)

## Woken priority-10 thread waits behind priority-1 spinners (every 10th wake)

Cause: ThreadData::GoesAway() / HasQuantumEnded() add 1 to fAdditionalPenalty on every
sleep (since 093c220267 "scheduler: Improve latencies", 2014-01-16; before, only CPU-bound
threads got it). Effective priority = priority - fPriorityPenalty - (fAdditionalPenalty %
effective), so a sleeping priority-10 thread cycles 10, 9, ..., 1. CancelPenalty() (on wake
after > base_quantum/2 of sleep) clears only fPriorityPenalty. At effective 1 it ties with
priority-1 threads and waits up to their quantum (5 ms in low latency mode). Haiku same.

priowake.c (laptop, 8 priority-1 spinners, 2000 wakeups of a priority-10 sleeper):
stock 2027-18: slow (>500 us) wakeups at gaps of exactly 10 (80 of 134 gaps; rest mostly
multiples of 10), worst 2.8-4.9 ms (priowake-stock-2027-18.txt).

Experiment (penalty-experiment.patch, 3rd commit): CancelPenalty() also clears
fAdditionalPenalty. Before = main f3139561f5 + ICI fix (dfafd4ef), after = same + experiment
(f31145f6), penalty-experiment.txt:

| test | before | after |
|---|---|---|
| priowake 2 ms gap: mean / worst / >500 us | 78 us / 2507 us / 122 | 2 us / 656 us / 1 |
| priowake 5 ms gap | 137 us / 4520 us / 160 | 5 us / 1488 us / 4 |
| priowake no spinners | 38 / 182 us | 30 / 408 us (noise) |
| fairness 8x prio10 900/100 us + 8 prio5 hogs | 38.2% / 60.3% | 35.2% / 63.3% |
| fairness 8x prio10 9000/1000 us | 60.7% / 38.4% | 87.1% / 12.3% |
| fairness 4x prio10 900/100 us | 23.7% / 74.7% | 22.7% / 75.6% |
| fairness 8x prio10 200/2000 us | 8.2% / 90.4% | 9.1% / 89.6% |

(fairness: CPU share of the priority-10 threads / of the priority-5 hogs.)
Trade-off: threads that sleep > 0.5 ms between bursts now keep full priority, so the
9000/1000 case takes the CPU it asks for from lower-priority hogs (12% left). Threads with
short sleeps (CPU-bound demotion via fPriorityPenalty) unchanged. Policy decision: ask user.

## Power saving mode: choose_core() NULL check (2026-12-12, not reproduced)

power_saving.cpp choose_core(): when the small task core is full and no core
in gCoreLoadHeap matches the thread's CPU mask, `core = choose_idle_core()` may
return NULL (no package with an idle core and gIdlePackageList empty), and the
next line dereferences it (`core->CPUMask()`) when the thread has a mask.
Reached on wake-up after > 100 ms sleep (cache expired) with every core above
kHighLoad. psmask.c (power saving mode, 2x/8x CPUs hogs, CPU-pinned threads
that sleep 150 ms) ran 30 s and 60 s on VM 109 (2 CPUs, gcc2) without a panic:
the cores apparently never all reached the high-load heap there. Candidate
one-line fix (`if (core != NULL && useMask && ...)`), not PR-ready without a
reproduction or instrumentation. psmask.c uses _kern_set_thread_affinity()
because the 2027-18 libroot has no pthread_setaffinity_np(); build with
`setarch x86 gcc` on VM 109 (gcc2 is C89).

## Load tracking and cpufreq hooks (2026-12-12, read, no PR)

- load_tracking.h compute_load(): `int32 newLoad = measureActiveTime * kMaxLoad`
  truncates the int64 product to int32 once more than ~2.1 s of active time
  is measured at once. Not reachable in practice: CPU and thread loads are
  recomputed at every reschedule (quantum <= 20 ms, real-time threads too),
  IRQ handler time is tiny. Haiku master same. Cosmetic fix only.
- CPUEntry::_RequestPerformanceLevel / intel_pstates: runs on the CPU itself
  with interrupts off; per-CPU entries; 50 ms minimal interval. OK.
  With HWP (laptop i7-7700HQ) increase_cpu_performance() returns
  B_NOT_SUPPORTED, so gTrackCPULoad is false and the hardware decides; low
  latency mode sets EPP 0 (full performance), power saving 0x80 (Linux's
  balance_performance). The EPB branch under sHWPActive is dead (sHWPActive
  needs EPP). Design notes, not bugs.
- amd_pstates: CPPC only, increase/decrease not supported; all CPUs write the
  same values to the shared sHWP* globals in set_normal_pstate (benign).
- Mode switch: cpu_set_scheduler_mode() runs after
  scheduler_set_operation_mode() returned, outside the scheduler locks, so
  call_all_cpus() there is fine.
