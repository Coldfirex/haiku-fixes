Title: scheduler: clear the additional penalty with the priority penalty
Branch: sched-cancel-additional-penalty

A thread that sleeps a lot regularly wakes up at a much lower priority than its own, and then waits up to a full quantum behind lower priority threads. For example, a priority 15 thread woken every 2 ms while priority 10 threads keep all CPUs busy (an interface thread during a build) waits more than 0.5 ms on 8% of its wake-ups, and up to 4-5 ms.

Since 093c220267 ("scheduler: Improve latencies"), every sleep adds one to a thread's `fAdditionalPenalty` (in `GoesAway()`, or in `HasQuantumEnded()` when the quantum is used up), and `_ComputeEffectivePriority()` subtracts `fAdditionalPenalty % priority`. `CancelPenalty()`, which runs when a thread wakes after sleeping more than half a base quantum, clears only `fPriorityPenalty`. So the effective priority of a thread that sleeps often steps down one level per sleep, P, P - 1, ..., 1, and starts over. Whenever it reaches the priority of the threads already running, it can no longer preempt them. The slow wake-ups in the tests below come exactly every P-th time: every 15th for a priority 15 thread, every 10th for a priority 10 one.

This change clears `fAdditionalPenalty` in `CancelPenalty()` too. A thread that wakes after a real sleep then runs at its full priority. Threads that sleep only briefly between bursts (less than half a base quantum, 0.5 ms in low latency mode) are not affected and keep both penalties, so the demotion of CPU-bound threads is unchanged. `CancelPenalty()` is also called by `scheduler_set_thread_priority()`, where starting over at the new priority is the expected result.

Trade-off: a higher priority thread that runs most of the time but sleeps longer than 0.5 ms between bursts now keeps its priority, and gets the CPU time it asks for at the expense of lower priority threads (see the last fairness row below: 9 ms bursts with 1 ms sleeps go from 61% to 87% of the CPU, the priority 5 threads from 38% to 12%).

Haiku master has the same code.

## Revert plan

Revert the commit. Nothing else depends on it. Without it, threads that sleep often again wake at a cycling, lower effective priority, and wait behind lower priority threads every P-th time.

## How this was tested

On a Dell XPS 15 9560 (Intel i7-7700HQ, 8 logical CPUs), low latency mode, with the RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18) and its kernel replaced. "before" is main f3139561f5 with the ICI message pool fix ("kernel/smp: handle own ICIs while waiting for a message with interrupts off", unrelated), "after" is the same plus this change; "stock" is the nightly's own kernel.

Wake-up latency: a priority 20 thread snoozes, notes the time and releases a semaphore; a sleeping thread notes when it runs. 2000 wake-ups per run, while spinning threads keep all CPUs busy. Mean / worst / wake-ups slower than 0.5 ms:

| sleeper vs spinners | gap | stock | before | after |
|---|---|---|---|---|
| priority 15 vs 8 x priority 10 | 2 ms | 97 us / 4.0 ms / 162 | 108 us / 4.8 ms / 164 | 2 us / 0.18 ms / 0 |
| priority 15 vs 8 x priority 10 | 5 ms | 158 us / 5.0 ms / 136 | 163 us / 5.0 ms / 145 | 2 us / 0.27 ms / 0 |
| priority 15 vs 16 x priority 10 | 5 ms | 222 us / 6.7 ms / 151 | 227 us / 5.3 ms / 171 | 2 us / 0.25 ms / 0 |
| priority 10 vs 8 x priority 1 | 2 ms | | 78 us / 2.5 ms / 122 | 2 us / 0.66 ms / 1 |
| priority 10 vs 8 x priority 1 | 5 ms | | 137 us / 4.5 ms / 160 | 5 us / 1.5 ms / 4 |
| priority 10, no spinners | 2 ms | | 38 us / 0.18 ms / 0 | 30 us / 0.41 ms / 0 |

In the stock and before runs, the gaps between slow wake-ups are 15 (or 14, 1 and multiples) for the priority 15 sleeper and 10 (or multiples) for the priority 10 one.

CPU shares: 8 priority 10 threads that spin for a burst and then snooze, and 8 priority 5 threads that only spin, for 5 s. Share of all CPU time of the priority 10 threads / of the priority 5 threads:

| priority 10 threads | before | after |
|---|---|---|
| 8, 900 us burst, 100 us sleep | 38.2% / 60.3% | 35.2% / 63.3% |
| 4, 900 us burst, 100 us sleep | 23.7% / 74.7% | 22.7% / 75.6% |
| 8, 200 us burst, 2 ms sleep (want 9.1%) | 8.2% / 90.4% | 9.1% / 89.6% |
| 8, 9 ms burst, 1 ms sleep | 60.7% / 38.4% | 87.1% / 12.3% |

The first two rows are threads with short sleeps, which keep their penalties: unchanged. The last row is the trade-off described above.

32-bit: `kernel_x86` builds with gcc2 on an x86_gcc2 hybrid system, no warnings in the changed file.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
