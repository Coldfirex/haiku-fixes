# kernel/signal: protect signal actions with signal_lock

`handle_signals()` locked the team's mutex for every signal it delivered, and `sigaction()` for every call, only to read or change the team's signal actions (`fSignalActions`). Threads of one team that signal themselves queued on that mutex: with two threads, `pthread_kill()` to self ran at a tenth of the single-thread rate and `sigaction()` at a thirtieth, while two processes doubled it. This matters for runtimes that signal their own threads: Go's preemption (SIGURG), JVM safepoints, SIGPROF profilers, POSIX timers with `SIGEV_SIGNAL`.

The signal actions are now protected by the team's `signal_lock`, which `handle_signals()` already holds while it dequeues the signal. Every access takes it: `sigaction()`, the `SA_ONESHOT` reset, the forced-signal and bad-signal-frame paths (they wrote the actions under `team_lock` only, which was already inconsistent), exec, fork, `waitpid()`'s `SA_NOCLDWAIT` check, the parent's `SA_NOCLDSTOP` check and `tcsetpgrp()`'s `SIGTTOU` check. The user debugger and the page fault handler read the actions through `sigaction()`, so they are covered. The team mutex is still taken where the thread list or the team's exit and exec state need it.

**Needs #1275, which is now merged; this branch is rebased on it.** With signals no longer serialized, a team can send signal ICIs fast enough to exhaust the ICI message pool while `signal_lock` is held, which hits the `are_interrupts_enabled()` assertion in `find_free_message()` that #1275 fixes. Main without this change can hit the same assertion under `stress-ng --wait` (seen on the 32-bit VM); this change makes it much more likely.

What I am unsure about: nothing specific. `signal_lock` is a spinlock, so it is now held for the copy of one `struct sigaction` in a few more places, never across anything that blocks.

## Found by / Standard / Other systems

- Found by: `sigscal` (pthread_kill() to self with a handler, sigaction() read+write, sigprocmask(), 1/2/4 threads or processes), written for a scaling audit.
- Standard: POSIX `sigaction()` and `pthread_kill()` say nothing about locking; the actions are per process.
- Linux protects `sighand->action[]` with `sighand->siglock`, the spinlock that also guards the pending queues (`do_sigaction()`, `get_signal()`); FreeBSD protects `ps_sigact` with `ps_mtx` (`kern_sigaction()`, `postsig()`). Neither takes a sleeping per-process lock to deliver a signal. Haiku has the same code as RenkuOS.

## Revert plan

Revert eb22593a85 (`signal.cpp`, `team.cpp`, `thread_types.h`). Nothing depends on it; a revert brings back the team mutex on every signal delivery and `sigaction()` call. No ABI change.

## How this was tested

`sigscal`, total ops/s. "Before" is a build of main f3139561f5 on x86_64 and the stock kernel of the nightly on the 32-bit VM; "with this change" is main + #1275 + this change on both.

| | before | with this change |
|---|---|---|
| x86_64 VM, 2 vCPUs: `pthread_kill()` to self, 1 / 2 threads | 948k / 95k | 991k / 1.55M |
| x86_64 VM: `sigaction()` read+write, 1 / 2 threads | 5.34M / 241k | 6.39M / 8.21M |
| x86 gcc2 VM, 2 vCPUs, 32-bit: `pthread_kill()`, 1 / 2 threads | 901k / 79k | 1.52M at 2 threads |
| x86 gcc2 VM: `sigaction()`, 1 / 2 threads | 4.28M / 139k | 7.23M at 2 threads |

Processes and `sigprocmask()` are unchanged.

stress-ng signal, fork, exec, wait and vfork stressors (kill, sigq, sigsuspend, sigpending, sigchld, sigsegv, sigtrap, sigrt, sigill, ...): on both VMs each passes or fails exactly as on the stock kernel (sigabrt, sigfpe, sigxfsz and sigvtalrm fail on stock too). A 10-minute mixed soak (kill, sigq, sigsuspend, sigchld, sigsegv, sigrt, fork, wait) on the 32-bit VM: no panic. Built without warnings for x86_64 and x86 gcc2.

stress-ng's `wait` stressor reports about 15% fewer bogo ops (x86_64, main + #1275 -> main + #1275 + this change: 19.9k -> 16.9k, 5 runs each, the control repeated afterwards). It counts only the wait results that say "continued", a timing-dependent share. A test that counts everything (`waitmix`: SIGSTOP/yield/SIGCONT loop, parent in `waitpid(WUNTRACED | WCONTINUED)`) shows the stop/continue rate within 2% (418k/s before, 411k/s after) and `waitpid()` returning 25-35% more often (2.7k/s -> 3.6k/s).

Machines: x86_64 VM on the RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, i.e. Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 1), only the kernel replaced; the x86 gcc2 VM on the nightly built 2026-12-06 (package revision 1) likewise.

## Known limits

- `pthread_kill()` at 4 threads on 2 vCPUs stays at the 2-thread rate (1.55M): what is left is `signal_lock` itself and the scheduler.
- The ICI pool exhaustion itself is #1275's subject, not changed here.

Assisted-by: Claude Opus 5.5
