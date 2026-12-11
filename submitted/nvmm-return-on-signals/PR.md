Title: nvmm: Stop executing the guest CPU if signals are pending.
Branch: nvmm-return-on-signals

This is Haiku's 9541654f92, unchanged apart from the trailers.

Note: the upstream commit message says no ICI is sent when a signal is sent. That doesn't hold in RenkuOS: `signal_interrupt_thread()` sends one to a running target thread (`call_single_cpu()`), so the guest exits at once.

`os_return_needed()` decides when the vCPU run loop goes back to user space. It only did that when the scheduler wanted the CPU, so a signal sent to a thread running a guest waited until the next reschedule. With this change it also returns when the thread has signals pending. The signal code already interrupts the CPU of a running target thread (`signal_interrupt_thread()`), which makes the guest exit, so the signal is handled within microseconds.

**Merge this after #1223 ("nvmm: don't pass the host's crystal clock leaf to VMX guests", CPUID leaf 0x15), not before.** QEMU kicks vCPU threads with signals. Without that fix, Linux guests run their APIC timer about 40 times too fast, and QEMU signals the vCPUs thousands of times a second. Main ignores most of those signals until the next reschedule. With this change each one becomes an exit to QEMU, and guests ran at about half speed (second table). With the CPUID fix in, this change costs nothing measurable.

## Revert plan

Revert the commit. Nothing depends on it.

## How this was tested

On a Dell XPS 15 9560 (Intel i7-7700HQ, CPUID 906E9, VMX with EPT), running a kernel and nvmm driver built from main 5aaed4d862. Each driver build was installed in turn as the only nvmm driver, with a reboot in between. The test programs (`nvstress` and scripts) are in the hf record.

| Test | main | this change |
|---|---|---|
| 50 signals to a thread running a spinning guest: time until the handler runs | mean 2.7 ms, worst 3.0 ms | mean 5 µs, worst 24 µs |
| SIGKILL a process running a spinning guest: time until it is gone (20 runs) | worst 4.3–5.2 ms | worst 1.0 ms |
| in-tree io_assist / mem_assist | all 52 pass | all 52 pass |

Real guest: Alpine Linux 3.25 under QEMU 8.2.2 `-accel nvmm`, 4 vCPUs, 1 GB:

| | main | this change only | CPUID fix only | both, plus the other audit fixes |
|---|---|---|---|---|
| sha256 of 256 MB | 1.5 s | 2.6–2.7 s | 1.45 s | 1.5 s |
| 1000 fork+exec | 1.37 s | 2.97 s | 0.40 s | 0.43 s |
| 20000 lines on the serial console | 6.0 s | 7.5 s | 2.5 s | 2.6–4.1 s |

With both fixes and the other audit fixes: 3 boot + workload + poweroff runs, and 3 runs killed mid-workload, all ok.

32-bit: not applicable. NVMM is built and packaged for x86_64 only.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
