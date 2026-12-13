Title: kernel/smp: handle own ICIs while out of messages with interrupts off
Branch: smp-ici-wait-irqs-off

A user program that signals running threads quickly panics the kernel:

```
PANIC: ASSERT FAILED (../src/system/kernel/smp.cpp:605): are_interrupts_enabled()
find_free_message(smp_msg**) + 0x4c
smp_send_ici + 0x40
call_single_cpu(unsigned int, void (*)(void*, int), void*, bool) + 0x4e
send_signal_to_thread_locked + 0x3b0
send_signal_to_thread + 0x85
send_signal_to_thread_id + 0x2c
send_signal_internal(int, unsigned int, sigval, unsigned int) + 0x161
_user_send_signal + 0x1a4
```

`find_free_message()` waits for a free ICI message with interrupts enabled, so the CPU keeps handling the ICIs that free messages, and it asserts that. Since 4cf76aa924 ("kernel/signal: Send ICIs for faster signal delivery"), `signal_interrupt_thread()` calls `call_single_cpu()` to interrupt a running thread, and it does so with the team's `signal_lock` held, so interrupts are off. Signal ICIs aren't deduplicated the way reschedule ICIs are, so a few senders use up the pool (4 messages per CPU), and the next sender hits the assertion. `KDEBUG_LEVEL` defaults to 2, so the assertion is active in normal builds, and an unprivileged program can panic the machine. Without the assertion, the CPU would spin with interrupts off, and if the messages in use are queued for that CPU, none comes back.

This change: if interrupts are already off, `find_free_message()` waits the way `find_free_message_interrupts_disabled()` does, processing this CPU's pending ICIs while it spins. That function moves above `find_free_message()` so it can be called. The interrupts-enabled path is unchanged. Processing pending ICIs while spinning with a spinlock held is what the kernel already does in `acquire_spinlock()`, in the SYNC wait of `smp_send_ici()`, and in `smp_send_multicast_ici_interrupts_disabled()`.

The scheduler's reschedule ICIs (`scheduler.cpp` enqueue and CPU disable) are also sent with interrupts off. They are at most one per CPU, but they share the pool, so this covers them too.

Haiku master has the same code.

## Revert plan

Revert the commit. Nothing else depends on it. Without it, signalling running threads quickly panics KDEBUG kernels again (the default), or can hang a CPU when assertions are off.

## How this was tested

On a Dell XPS 15 9560 (Intel i7-7700HQ, 8 logical CPUs), using the RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, which is a build number, Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18) with its kernel replaced, and a small test program: N threads spin in user space, M threads call `pthread_kill(SIGUSR1)` at random spinning threads, for a set time.

| kernel | run (seconds, spinners, senders) | result |
|---|---|---|
| main a9dd97a717 | 20, 4, 4 | panic above within seconds |
| main f3139561f5 + this change | 60, 4, 4 | ok, 148 M signals sent |
| | 60, 8, 8 | ok, 246 M |
| | 120, 16, 16 | ok, 505 M |
| | 300, 8, 32 | ok, 1240 M |

The "before" kernel is main a9dd97a717, the "after" kernel main f3139561f5 plus this change. f3139561f5 is 16 commits after a9dd97a717, and none of them touch `smp.cpp`, `arch_smp.cpp` or `smp.h`, so the ICI code differs between the two kernels only by this change.

The "after" kernel also had a test-only counter (not part of this change) that logs each power of two of the times `find_free_message()` found the pool empty with interrupts off. It logged up to #64, so the new path ran 64 to 127 times, where the old kernel panicked the first time. Nothing else in the syslog.

32-bit: `kernel_x86` builds with gcc2 on an x86_gcc2 hybrid system, no warnings in the changed file.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
