Title: nvmm: don't pass the host's crystal clock leaf to VMX guests
Branch: nvmm-cpuid-hide-crystal

Linux guests under NVMM took thousands of timer interrupts a second while idle, and every one is an exit to the virtual machine monitor.

NVMM passed CPUID leaf 0x15 (TSC and core crystal clock) to the guest unchanged. When that leaf reports a crystal, Linux sets its local APIC timer frequency from it instead of measuring the timer. On this Kaby Lake laptop that's 24 MHz, but the local APIC is emulated by the VMM at its own rate: QEMU runs it at 1 GHz. Every timer the guest set fired about 42 times too early, and the guest set it again.

In the guest's `/proc/timer_list` the lapic clock event device showed 1.495 MHz (24 MHz / 16); QEMU's real rate is 62.5 MHz (1 GHz / 16). An idle Alpine guest took about 9700 local timer interrupts a second. With the leaf zeroed, the guest measures the timer, gets 62.5 MHz, and takes about 120 a second.

Leaf 0x16 (processor frequency) is still passed through; Linux only uses it for the crystal when leaf 0x15 has one. AMD has no leaf 0x15, so the SVM backend needs no change.

Haiku master has the same code.

## Revert plan

Revert the commit. Nothing depends on it. "nvmm: Stop executing the guest CPU if signals are pending" should not be merged without this change (see that PR).

## How this was tested

On a Dell XPS 15 9560 (Intel i7-7700HQ, CPUID 906E9, VMX with EPT), running a kernel and nvmm driver built from main 5aaed4d862. Main's driver and this branch's driver were each installed in turn as the only nvmm driver, with a reboot in between.

Guest: Alpine Linux 3.25 (`alpine-virt` ISO, Linux 7.3.7) under QEMU 8.2.2 from HaikuPorts, `-accel nvmm -m 1024`, serial console. The scripts are in the hf record.

| 4 vCPUs | main | this change |
|---|---|---|
| boot to the login prompt | 13–15 s | 10 s |
| 1000 fork+exec of `/bin/true` | 1.37 s | 0.40–0.42 s |
| 200 × (busybox `usleep 1000`) | 0.58 s | 0.33–0.35 s |
| 20000 lines on the serial console | 6.0 s | 2.5 s |
| sha256 of 256 MB | 1.5 s | 1.45 s |
| guest local timer interrupts at the end of the run, per vCPU | 63000–172000 | 3600–6600 |

With 1 vCPU, the serial console test went from 4.4 s to 2.6 s.

This change alone: 2 boot + workload + poweroff runs ok. With the other NVMM fixes from this audit as well: 3 boot runs, 3 runs killed mid-workload with SIGKILL, and the in-tree io_assist / mem_assist tests, all ok.

32-bit: not applicable. NVMM is built and packaged for x86_64 only.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
