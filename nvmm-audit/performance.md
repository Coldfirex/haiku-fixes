# NVMM performance: bottlenecks found (2026-12-11)

Laptop .130: Dell XPS 15 9560, i7-7700HQ (4 cores / 8 threads, VMX + EPT), kernel + nvmm from
main 5aaed4d862. Guest: Alpine 3.25 virt ISO (Linux 7.3.7) under QEMU 8.2.2 (HaikuPorts)
`-accel nvmm -m 1024`, serial console. Scripts in test/: vmperf.sh, vmperf2.sh, vmcmd.sh,
hosttimer.c, hostwake.c, nvstress exitbench. Driver ALL = the four audit fixes.

## 1. NVMM: guest APIC timer storm from CPUID leaf 0x15 (fixed: nvmm-cpuid-hide-crystal)

NVMM passed CPUID leaf 0x15 (TSC / crystal clock) through. Linux then takes its local APIC
timer frequency from the crystal (24 MHz, /16 = 1.495 MHz in /proc/timer_list) instead of
calibrating it, but QEMU emulates the APIC timer at 1 GHz (/16 = 62.5 MHz). Every timer fired
~42x early and was reprogrammed: an idle guest took ~9700 local timer interrupts/s (each an
exit to QEMU), ~180000 by the login prompt.

With the leaf zeroed: guest calibrates 62.5 MHz, ~123 LOC/s idle, ~4300 at login.

| (Alpine, 4 vCPUs unless noted) | ALL | ALL+C |
|---|---|---|
| boot to login | 15-16 s | 9-11 s |
| 1000 fork+exec | 2.84-2.97 s | 0.42-0.43 s |
| same, 1 vCPU | 0.71 s | 0.25 s |
| 200 x (busybox usleep 1 ms) | 0.85-1.07 s | 0.33-0.37 s |
| 100 x usleep 10 ms (1.0 s ideal) | 1.38 s | 1.07 s |
| 20000 lines on the serial console | 7.1-8.3 s | 2.6-4.1 s (1 vCPU: 4.5 -> 2.6 s) |
| sha256 256 MB | 3.1-3.6 s | 1.5 s |
| first touch 512 MB / again | 0.76 / 0.38 s | 0.58 / 0.18 s |
| boot+workload+poweroff x3, SIGKILL mid-workload x3 | ok | ok, no memory growth |

Against stock, each change alone (4 vCPUs):

| | stock A | C only | S only | ALL+C |
|---|---|---|---|---|
| boot to login | 13-15 s | 10 s | 16 s | 9-11 s |
| sha256 256 MB | 1.5 s | 1.45 s | 2.6-2.7 s | 1.5 s |
| 1000 fork+exec | 1.37 s | 0.40-0.42 s | 2.97 s | 0.43 s |
| 200 x (fork + usleep 1 ms) | 0.58 s | 0.33-0.35 s | 1.00 s | 0.33-0.37 s |
| 20000 serial lines | 6.0 s | 2.5 s | 7.5 s | 2.6-4.1 s |

S (nvmm-return-on-signals) alone makes guests ~2x slower: QEMU kicks vCPUs with signals for
every storm interrupt; stock ignores them until a reschedule, S turns each into an exit. With C
there is no cost. ALL (L+V+S+X, no C) was slower than stock for the same reason. Merge C first.
Stock also passed the real-guest runs (3 boots, 3 kills, 3 VMs at once): QEMU doesn't hit the
os_vmobj_map deadlock in normal use.

Same code in NetBSD's NVMM (leaf 0x15 passed through).

## 2. RenkuOS core: deep C-states on every short sleep (x86_cstates)

Host only, no VM (hostwake.c): wake a thread blocked in pthread_cond_wait / poll on a pipe.

| gap between wakeups | cond | pipe |
|---|---|---|
| 0.2 ms | 3.7 us mean, 33 worst | 4.1 / 26 |
| 2 ms | 56 us mean, 175 worst | 60 / 176 |

Signal to a sleeping thread (2 ms gap): 59 us mean. To a spinning thread: 2 us.

Cause, src/add-ons/kernel/power/cpuidle/x86_cstates/x86_cstates.cpp:
- the C-state is chosen only from a running average of the CPU's idle time in 500 us steps
  (BASE_TIME_STEP; 125 us in power-saving mode), up to the deepest state. Exit latency and
  target residency of each state are never considered (Linux intel_idle has per-model tables;
  KBL C8 exit 200 us). A thread sleeping ~1-2 ms in a loop - a halted vCPU, QEMU's timer and
  main loop - puts its CPU into the deepest state, and each wakeup pays its exit latency.
- MONITOR is armed on a local dummy, so only an interrupt wakes the CPU: every cross-CPU
  wakeup needs an IPI too (Linux monitors the idle thread's flags, a store wakes it).
- the Skylake C5/C6 quirk is applied to model 0x5e only.

Host timers are fine (hosttimer.c): poll/ppoll/nanosleep 1 ms -> 1.11-1.15 ms, 100 us -> 103 us.

Proof: one boot with x86_cstates blocked (packagefs BlockedEntries in
/boot/system/settings/packages; removed again after), idle = HLT:

| | C-states driver | blocked |
|---|---|---|
| cond wakeup, 2 ms gap | 56 us mean | 5.5 us |
| pipe wakeup, 2 ms gap | 60 us | 5.5 us |
| signal to sleeping thread | 59 us | 9.4 us |
| guest (ALL+C, 4 vCPUs): 20000 serial lines | 4.1 s | 2.5 s |
| guest: 200 x fork + usleep 1 ms | 0.37 s | 0.32 s |
| guest: 1000 fork+exec | 0.43 s | 0.43 s |

Blocking is not the fix (idle power): the state choice should weigh exit latency and target
residency against the predicted idle time, like Linux's menu/teo governors with intel_idle.

Side note: priority-1 spinners on every CPU (nidle.c) made wakeups worse, 80-150 us mean and
up to 4.5 ms: a woken priority-10 thread sometimes waits most of a quantum behind a
priority-1 thread (scheduler starvation avoidance?). Not chased further.

## 3. NVMM: SMP guests pay for every IPI in QEMU

fork+exec (ALL+C): 4 vCPUs 0.43 s, 1 vCPU 0.25 s; unchanged with C-states blocked. The local
APIC is emulated in QEMU user space: each guest IPI (reschedule, TLB shootdown, function call)
is an exit to QEMU, which then has to kick the target vCPU thread with a signal (libnvmm has no
nvmm_vcpu_stop(), NVMM_USER_VERSION 1; NetBSD added it in version 2) or wake it from its halt
condvar. No in-kernel LAPIC, no posted interrupts/APICv. Profile: send_signal_to_thread,
handle_signals, user_atomic_or ~3.4% of QEMU's time in the serial run.

## 4. Serial output: profile (ALL+C, 4 vCPUs, `seq 1 100000`, profile -k -f)

| share of QEMU time | what |
|---|---|
| 62% | vmx_vcpu_run (mostly guest time) |
| 17% | nvmm_assist_io / QEMU I/O emulation |
| 6.3% | one writev() per character to QEMU's stdout (a BFS file here), 5.5% in bfs_write |
| 3.7% + 2.5% | QEMU's BQL handoffs; _user_mutex_unblock syscalls |
| 3.2% | runtime_loader TLS lookups (finding 5) |

Now on par with TCG (ALL+C 1 vCPU 2.6 s, C-states blocked 4 vCPUs 2.5 s; TCG 2.5 s). Per
character the guest's 8250 driver makes 4-6 port I/O exits.

RenkuOS core, BFS (smallwrite.c): a 1-byte append costs 2.72 us (64 B: 2.72, 4 KB: 3.28;
/dev/null 0.20 us): every append starts a transaction and writes the inode back.

## 5. RenkuOS core: TLS access through __tls_get_addr (runtime_loader)

tlsbench (shared library, -ftls-model=global-dynamic): 10.25 ns per access vs 1.66 ns for a
plain call: 8.6 ns extra (glibc's fast path is ~1.5-2.5 ns). libroot's __tls_get_addr calls
__gRuntimeLoader->get_tls_address(), which builds a DynamicThreadVector and goes through the
out-of-line operator[], TLSBlockTemplates::Get() and GetGeneration(-1) on every access. QEMU
profile share: idle (boot) 9.5%, fork 4.2%, serial 3.2%. A fast path (DTV + generation check
inline in libroot) would help every -fPIC TLS user. High-risk path (REVIEW.md §4).

## 6. Measured, fine

- exit round trip to user space and back (nvstress exitbench): 2.6-2.8 us, ~380k exits/s.
- signal to a thread running a guest, with nvmm-return-on-signals: 5 us mean, 24 us worst
  (stock 2.7 ms). Earlier "105 us" was the test's snooze(100) polling; it now spins.
- first touch of guest RAM: 512 MB 0.76 s vs 0.38 s when already mapped: ~2.9 us per 4 KB
  EPT fault (vm_soft_fault + zeroing). EPT maps 4 KB pages only (no 2 MB pages): more faults
  and TLB pressure, a large change.
- CPU-bound work: sha256 256 MB 3.1 s at 1 or 4 vCPUs. TCG 14 s for 512 MB vs NVMM 5.1 s.

## 7. Kernel: EPT/RVI Flush() never reset fInvalidPagesCount (branch nvmm-ept-flush-reset)

X86VMTranslationMapEPT/RVI::Flush() call NVMM's TLB flush callback (os_ipi_kickall:
call_all_cpus_sync to every CPU) but, unlike X86VMTranslationMap::Flush(), never reset the
count, so every later Flush() under the same lock kicks all CPUs again (UnmapPages() flushes
per page table, Unlock() once more).
Measured on a kernel with the fix (C-states blocked both times): nvstress maplock2 30 s
56707 / 56646 remaps vs 56729 / 56680 before; assist, maplock, life ok. No measurable effect:
the extra kicks need a large mapped range unmapped (one per 512 pages), and machine teardown
skips invalidation. Correct but not worth a PR alone; kept unsubmitted.

## Other improvement areas (not done)

- nvmm_vcpu_stop() (NetBSD libnvmm v2 + comm page stop flag): QEMU kicks without signals.
- 2 MB EPT mappings for guest RAM.
- no `arat` in guest CPUID (leaf 6 zeroed). Low value: guests idle with HLT, the HPET
  broadcast device stayed unused (next_event never) in /proc/timer_list.

## 2026-12-11: kick only guest CPUs (item 2) and the EPT fault pre-check (item 3)

Laptop, LAB kernel (rev 94) unless noted; drivers U (main + #1223-#1227 + #1234), K (U +
os_ipi_kick: only CPUs running the machine's vCPUs, branch nvmm-kick-guest-cpus), F (U with the
LookupArea() pre-check in os_vmspace_fault() removed), U2 (U again).

| | U | K | F | U2 |
|---|---|---|---|---|
| exit (us) | 2.6 | 2.6 | 2.6 | 2.6 |
| mmio exit (us) | 2.70 | 2.71-2.74 | 2.74-2.76 | 2.70-2.73 |
| fresh page fault (us/page) | 3.31-3.33 | 3.12-3.16 | 3.29-3.34 | 3.30-3.33 |
| maplock 30 s remaps | 2.006M | 2.336M | 1.750M | 2.001M |
| Alpine 4 vCPU boot / fork / sha | 10-12 s / 0.45-0.48 / 1.5 | same | same | same |

Item 3: no change. Without the pre-check, faults on GPAs with no area (MMIO, LAPIC) go through
vm_soft_fault() and its locking, and maplock's guest runs collapsed (5517 in 30 s). The pre-check
stays; the double lock is cheap next to the rest of the fault.

Item 2: submitted/nvmm-kick-guest-cpus (+18% maplock, kicks within us; Alpine unchanged). On the
fixed kernel (rev 95, nvmm-nested-protect): maplock U 1.995M, K 2.355M; kickrace mean latency at
2/4/7 vCPUs U 8.2/27.7/91.5 us, K 8.9/19.4/120.5 us, and 3.8-4.0 ms with the kick disabled.

The kickrace test (nvstress) found a host panic first: submitted/nvmm-nested-protect.

Open: the Dec 8 nightly kernel (2027-18) + driver U gives 4-vCPU Alpine boot 15 s and fork
1.27-1.36 s, against 0.45 s on the LAB kernel: cause unknown (TODO).
