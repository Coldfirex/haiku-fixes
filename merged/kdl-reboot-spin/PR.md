Title: kernel/x86: busy-wait after the keyboard controller reset
Branch: kdl-reboot-spin

The kernel debugger's `reboot` command can panic instead of rebooting:

```
PANIC: common_snooze_etc(): called with interrupts disabled, timeout 500000
common_snooze_etc + 0xf4
arch_cpu_shutdown + 0x7b
cmd_reboot + 0x0e
invoke_debugger_command + 0xe8
```

`arch_cpu_shutdown()` first tries ACPI, but not while the kernel debugger is running (`acpi_shutdown()` returns early then). It then falls back to resetting the machine through the keyboard controller: it disables interrupts, writes `0xfe` to port `0x64`, and waits 0.5 s with `snooze()` before trying `x86_reboot()`. `snooze()` must not be called with interrupts disabled. KDEBUG kernels panic on it (the check in `common_snooze_etc()`), and in the kernel debugger no thread can sleep at all. So on machines where the keyboard controller reset doesn't take effect at once, the `reboot` command panics, and `x86_reboot()` is never tried. The same happens outside the debugger on a KDEBUG kernel whenever the ACPI reboot fails.

This change waits with `spin()` instead, which busy-waits on `system_time()` and works with interrupts disabled and in the kernel debugger.

Haiku master has the same `snooze()`.

## Revert plan

Revert the commit. Nothing else depends on it. Without it, `reboot` in the kernel debugger panics again on machines where the keyboard controller reset is slow or missing.

## How this was tested

On a Dell XPS 15 9560 (Intel i7-7700HQ), running the RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, which is a build number, Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18). "Without" is that nightly's own kernel, whose `arch_cpu_shutdown()` is the same as on main; "with" is a kernel built from main a9dd97a717 plus this change, installed into the same system.

| | without | with |
|---|---|---|
| Alt+SysRq+D, then `reboot` in the kernel debugger | panic above | reboots |
| normal reboot from the Deskbar | reboots | reboots |

The disassembly of the built kernel shows `arch_cpu_shutdown()` calling `spin()` and then `x86_reboot()`.

32-bit: kernel_x86 builds with gcc2 on VM 109 (x86_gcc2 hybrid), no warnings in the changed file. Not boot-tested: in a VM the keyboard controller reset always works, so this code is never reached.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
