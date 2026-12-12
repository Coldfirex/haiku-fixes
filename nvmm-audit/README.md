# NVMM Haiku-glue audit (started 2026-12-11)

Scope (TODO.md): the Haiku-specific code around NVMM, not the imported
reference implementation: nvmm_haiku.cpp, nvmm_os.h, VMVirtualAddressSpace.*,
include/machine/*, plus Haiku's edits inside the imported files.
Base: RenkuOS main 5aaed4d862. Testing on the laptop only (Intel i7-7700HQ,
VMX + EPT), as the user decided on 2026-12-10.

## Test setup (laptop)

- `~/nvmm/tree`: own clone of main 5aaed4d8, configured with `../configure`,
  `jam -q -j6 kernel_x86_64 nvmm`. Variants of the driver in `~/nvmm/bin/<v>/nvmm`:
  A = stock, L = lock-order fix, V = address-space leak fix, LV = both.
- Test system package `haiku-nvmmA` = the installed haiku 2027-18 package with
  kernel_x86_64 from the tree and the stock driver (revision 91). Driver
  variants go in as non-packaged overrides (`use.sh <v>`, reboots).
  Restore: `pkgman install ~/nvmm/pkg/orig-haiku-2027-18.hpkg` (md5 de043fee),
  `use.sh none`, reboot.
- Tests: the in-tree tests (src/tests/add-ons/kernel/drivers/nvmm: io_assist,
  mem_assist, preempt_race) built by hand against libnvmm, and
  `test/nvstress.c` (sig, kill, close, maplock, maplock2, life, killmap,
  hvasize). `test/run.sh <variant> <suites>` runs them, logs in
  `~/nvmm/results/<variant>/`.

## Where NVMM comes from (checked 2026-12-12)

- Written by Maxime Villard in NetBSD (2018-2020; his last NetBSD commit 2020-09-08). His page
  https://m00nbsd.net/4e0798b7f2620c965d0dd9d6a7a2f296.html (m00nbsd.net = the domain in the
  copyright lines; page created 2018, updated 2025-10) says "NVMM development was then moved to
  GitHub" and links only DragonFly's tree for source:
  - https://github.com/DragonFlyBSD/DragonFlyBSD/tree/master/sys/dev/virtual/nvmm
  - https://github.com/DragonFlyBSD/DragonFlyBSD/tree/master/lib/libnvmm
  - https://github.com/DragonFlyBSD/DragonFlyBSD/tree/master/test/testcases/libnvmm
- The "NVMM Reference Implementation" (Maxime's own tree; no public repo found) reaches the public
  through DragonFly: Aaron LI (Weitian Li) commits batches with "Obtained-from: NVMM Reference
  Implementation". Haiku imported the same code: 8b7bc49ce0 (2024-05, "Import NVMM code from
  DragonFlyBSD", byte-identical to DragonFly then), 44e8f636b1 (2026-08-31) and fa787595 =
  RenkuOS 34c74e759d (2026-11-13) "from the upstream Reference Implementation". Our tree after
  34c74e759d equals DragonFly 02283a7a71 (2026-11-18) apart from DragonFly-only #ifdef blocks
  (nvmm.c 0 lines differ, vmx 71, svm 170), so Haiku got that batch 5 days before DragonFly.
- NetBSD's tree is a separate fork maintained by others since 2020 (riastradh, nia, reinoud,
  yamt): it has nvmm_vcpu_stop() (libnvmm v2 / kernel v2, reinoud 2021, race fix 2026-08),
  suspend/resume, XSAVE beyond x87/SSE (2026-07), #CP, VMCS_EXIT_REASON-after-failed-entry fix;
  it lacks the reference's 2026 OS-independence, event-injection, CR0.NE, dynamic
  XCR0/CR4/EFER, CPUID/XSETBV and libnvmm page-walker work. Version numbers clash (NetBSD kern v2
  = stop; reference kern v2/v3 = comm page in kernel, comm_size). Our files differ from NetBSD's
  by 850-1550 lines each.
- Sync survey of the 8 post-2026-11-18 DragonFly commits started, then dropped (user, 2026-12-12).
- Policy: sync from DragonFly's tree (the public reference); port NetBSD-only pieces
  (nvmm_vcpu_stop, possibly XSAVE-beyond-SSE, VMCS_EXIT_REASON fix) by hand.

## Upstream Haiku NVMM commits RenkuOS doesn't have

| Haiku | What | RenkuOS |
|---|---|---|
| 9708742299 | disable interrupts before touching thread->cpu in os_preempt_* (Haiku #20224) | Not needed: RenkuOS fixed the same race another way, a per-thread count (75322b3ca0, RenkuOS #148). The TODO's "first: import 9708742299" is dropped. |
| da51075c78 | RemoveAndPut() instead of Put() in os_vmspace_destroy (Haiku #20428) | Missing. Not enough by itself; see finding 2. |
| 9541654f92 | os_return_needed() also returns when signals are pending | Missing. Measured on the laptop: signals reach a thread running a spinning guest in 2.7 ms mean, 3.0 ms worst (the run returns at every scheduler quantum), and SIGKILL takes 5 ms. Worth importing as its own small PR (latency only, not a hang). |

## Findings

1. **Deadlock: os_vmobj_map() locks the cache before the address space.**
   vm_soft_fault() read-locks the address space, then locks the area's cache
   (vm_area_get_locked_cache). os_vmobj_map() locks the vmobj cache, then
   write-locks the address space. A guest fault on guest RAM (os_vmspace_fault)
   while another thread maps the same hva range at another GPA deadlocks both.
   Same for a host thread touching the hva range. Found by nvstress maplock2:
   on stock (packaged driver and main) every thread of the test team
   hangs within the first second, unkillable (SIGKILL doesn't remove the team),
   and every later NVMM user hangs too (machine_create write-locks every
   machine slot); only a reboot helps. Any unprivileged app can do this.
   Fix: lock the address space first; also unlock it if the cache lock fails
   (the old code left the cache locked when WriteLock() failed).
   Branch nvmm-vmobj-map-lock-order.
2. **Leak: a destroyed machine's address space is never freed.**
   os_vmspace_destroy() calls Put(). Put() deletes an address space only by
   looking its ID up in sAddressSpaceTable, but VMVirtualAddressSpace has ID -1
   and was never inserted, so the object, its EPT translation map and the
   map's page tables leak. nvstress life: ~4.2 pages (17 KB) of RAM and ~4.7 KB
   of kernel heap per machine, still gone after the process exits (+8073 pages
   for 1922 machines; linear). Haiku's da51075c78 (RemoveAndPut) deletes the
   areas, but RemoveAndPut() ends in the same Put(), so Haiku still leaks the
   object. Fix: RemoveAndPut(), then delete the address space.
   Branch nvmm-vmspace-destroy-leak.
3. **Panic on CPUs without XSAVE.** haiku_get_xsave_mask() returns 0 there, and
   haiku_save_fpu()/haiku_restore_fpu() panic on any mask but x87 and x87|SSE:
   the first vCPU run on Nehalem/Westmere/AMD 10h panics. Fix: FXSAVE/FXRSTOR
   for a 0 mask. Tested with a test-only hook forcing the 0 mask (no such CPU).
   Branch nvmm-fpu-without-xsave.
4. **Signals wait for a reschedule.** Haiku's 9541654f92 (os_return_needed()
   also checks pending signals), cherry-picked: 2.7 ms -> 5 us. Must merge
   after finding 5, or real guests get ~2x slower. Branch nvmm-return-on-signals.
5. **Guest APIC timer storm (CPUID leaf 0x15 passed through).** Linux takes
   its APIC timer rate from the host crystal (24 MHz) while QEMU emulates
   1 GHz: timers fire ~42x early, ~9700 timer exits/s idle. Fix: zero the
   leaf. Real guests: fork+exec 3x faster, serial 2.4x, boot 13-15 -> 10 s.
   Branch nvmm-cpuid-hide-crystal. Found by the performance work below.
6. **Every user-memory copy goes the wrong way.** nvmm_os.h maps the NetBSD
   copyin/copyout (source first) to user_memcpy (destination first). VCPU
   configure writes uninitialized kernel heap over the caller's structure and
   applies that garbage (CPUID masks/exits, TPR exits never worked; kernel heap
   leak); NVMM_CTL_MACH_INFO leaks kernel stack and fails. Haiku master has
   the same lines. Found by the DragonFly toyvirt demo, proven by
   test/cpuidmask.c. Branch nvmm-user-copy-order. No visible change for QEMU
   guests (kvm-unit-tests and timings identical with and without it).

## Second round (2026-12-11 afternoon): ported tools, kvm-unit-tests

Kernel "LAB" = main c7defe4247 + NVMM PRs #1223-#1227 + kernel PRs #1083
#1084 #1086 #1087 #1088 #1092 #1094; driver LAB, and U = LAB + finding 6.
LAB sanity (assists, sig 5 us, close, life, maplock2, 2 VM boots, 2 kills)
ok. Results in results/LAB, LAB2 (LAB driver), U.

- DragonFly calc-vm / toyvirt / smallkern, ported in test/dfly-port: calc-vm
  200/200; toyvirt+smallkern identical to upstream on U (LAB: NX not hidden,
  finding 6).
- kvm-unit-tests 1ec8933 under QEMU 8.2.2, test/kut.sh, NVMM (LAB and U give
  the same results) against TCG on the same machine:
  - pass on NVMM: smptest, smptest3, access, smap, eventinj, idt_test, memory,
    realmode, setjmp, sieve, xsave (299), rmap_chain, pcid (3), rdpru, umip,
    la57, intel_iommu, all vmexit_* except vmcall (cpuid 4790 cycles, IPI
    ~51000, mov to/from cr8 ~3570, inl pmtimer 9408). Several of these time
    out or fail under TCG.
  - fail under TCG as well (test newer than QEMU 8.2, or KVM-specific):
    xapic, x2apic ("APIC should be fully enabled by startup code"), ioapic
    (hangs after its checks), apic_sparse, hypercall, vmexit_vmcall.
  - NVMM only, expected: syscall (compat-mode SYSCALL with an AMD vendor
    string; Intel hardware #UDs, KVM emulates it); apic_sparse (APIC id 255
    used as the vCPU number, NVMM_MAX_VCPUS is 128, as on NetBSD); pku/pks
    (no PKU on Kaby Lake); tsc (NVMM hides RDTSCP, as on NetBSD).
  - NVMM only, limitations shared with NetBSD:
    - emulator: QEMU aborts with "Mem Assist Failed": libnvmm's instruction
      emulator has no ADD (it has or/and/xor/sub/cmp/test/mov/movs/stos/lods/
      bt/xchg/movzx). A guest doing ADD on device memory kills QEMU.
    - msr/msr64: 1035 "expected #GP, got none": unknown MSRs read as 0 and
      ignore writes instead of faulting.
  - NVMM only: s3 (guest reports failure after the S3
    wake; same with LAB, so not finding 6). Cause: QEMU 8.2 nvmm-all.c with
    libnvmm v1 (no nvmm_vcpu_stop) kicks itself with a signal whose handler
    runs before nvmm_vcpu_run(), so nothing is pending and the vCPU re-enters
    the guest after a stop request (here the S3 outw) until the next exit;
    the guest writes the flag the test checks. Same race delays every QEMU
    stop (pause, reset, suspend). Fix = libnvmm v2 nvmm_vcpu_stop() (comm
    page stop flag + NVMM_VCPU_EXIT_STOPPED), already on the TODO list.
  - not run: tests that need -cpu host, KVM PV features, nested VMX/SVM,
    hyperv, PMU.

Performance work (real guests under QEMU, host-only benchmarks, profiles), with
core RenkuOS bottlenecks (C-state choice, TLS lookups, BFS small appends) and
the unsubmitted EPT/RVI Flush() fix (branch nvmm-ept-flush-reset):
see performance.md.

Real guests: Alpine Linux 3.25 under QEMU 8.2.2 -accel nvmm (installed on the
laptop from HaikuPorts): test/vmtest.sh, vmperf.sh, vmperf2.sh, vmcmd.sh,
prof.sh.


## Code-read findings, not yet tested

- os_vmspace_create(): `new(std::nothrow)` translation map used without a
  NULL check (SetFlushCallback on NULL).
- nvmm.c (imported) never checks os_mem_alloc/os_mem_zalloc/os_vmspace_create/
  os_vmobj_create results: on NetBSD they use KM_SLEEP and can't fail; Haiku
  maps them to malloc/calloc. nvmm_machine_create (mach->vm, commvmobj),
  nvmm_hva_map (hmapping->vmobj, user-sized), machine/vcpu configure, the
  machdata allocations in the VMX/SVM backends.
- os_vmobj_create(): page count kept in int32 (`size / PAGE_SIZE`), so a large
  hva_map size truncates. nvstress hvasize (ALL+C): 0/unaligned EINVAL,
  2 GB and 4 GB+4 KB ok, 64 GB and more ENOMEM, no crash; the cast is still
  wrong past 2^31 pages (8 TB), unreachable today.
- nvmm_control_hook(): BStackOrHeapArray result not checked (len is at most
  IOCPARM_MAX, so only under memory pressure).
- os_cpuset_init() uses `new`, os_cpuset_destroy() uses free().
- ilog2() macro lacks outer parentheses; both users are safe today.
- os_vmobj_unmap() passes `end - start - 1` as the size; harmless because
  vm_unmap_address_range() rounds up to pages.
- nvmm_open_hook(): O_WRONLY opens get nvmm_root_owner (may control every
  machine). On NetBSD the device node's permissions limit that to root;
  on RenkuOS /dev/misc/nvmm is crw-r--r-- owned by uid 0, so the same holds
  (checked 2026-12-11).
- toyvirt port: smallkern's set_sys_gdt() does `&gdt64_start + slotoff` on a
  `uint64_t **`, writing the TSS descriptor 192 bytes past the GDT (into
  tmpstk, unused by then). Upstream demo bug, harmless, not ours.

## Test results

See `results/` (copied from the laptop) and the STATUS of each fix folder.

2026-12-11: laptop ~/nvmm/pkg/haiku-nvmmLAB.hpkg rebuilt as rev 94 with the LAB driver (725211dc; the rev 93 build had stale variant A, 23bbe775). Verified on the laptop: kernel 0d05b49f + driver 725211dc load, io_assist/mem_assist pass, cpuidmask fails as LAB should (no #1234). Copy also on VM 108 ~/nvmm/pkg.

## Laptop test setup: driver overrides (learned 2026-12-12)

- A non-packaged nvmm override is not enough: after the driver unloads,
  devfs can reload the packaged copy instead (a killmap deadlock on
  2027-18 + "U" turned out to be the stock packaged driver: its
  os_vmobj_map return offset +0x7b matched only the packaged binary).
  Hide the packaged copy with /boot/system/settings/packages:
  `Package haiku { BlockedEntries { add-ons/kernel/drivers/bin/nvmm
  add-ons/kernel/drivers/dev/misc/nvmm } }`, then reboot.
- A driver must run on the kernel it was built against: U (LAB tree) on the
  stock 2027-18 kernel panicked at once (EPT UnmapPages -> smp_broadcast_ici
  called a NULL function, SMEP violation at 0x0).
- So: earlier "override on stock kernel" results may have run the stock
  driver. Results taken on the haiku-nvmm* packages (LAB/P) used the
  driver from the matching package or tree.

## killmap "kernel area leak": not a leak (checked 2026-12-12)

- Earlier "+17 kernel areas" after killmap (LAB + U) was first-use cost:
  with a fresh boot, round 1 adds the driver images (nvmm/mem/poke
  text+data), 8 os_contigpa_zalloc_area (per-CPU), and kernel stack cache
  growth. Later rounds: +0 areas (5 x 20 kills on haiku-nvmmP + U, driver
  verified with listimage and the packaged copy blocked).
- nvstress killmap now keeps /dev/misc/nvmm open and warms up with one
  killed child before the snapshot: 4 x 20 kills, +0 areas each, no
  unkillable child.
