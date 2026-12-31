# slab-depot-percpu: port of air/OS ea7797773e (kernel slab per-CPU depot stores + slab area bitmap)

Draft PR #2180. Claimed by perf-scaling (4b00da), 2026-12-25, user decision (port rather than a small own fix). Branch
slab-depot-percpu (4211c809ff on main dc576f1bff), author jmgasper (air/OS), Ported-from + Ported-from-license: MIT.
Code identical to air/OS (git patch-id f5c57e4be89c both). Test stack sdp-stack = main + nvmm-audit slab-audit F1-F4
(a3570f803e, 7fecb52034, 8959b5797b, 9424e2934d; they land first) + the port; PR to stack on / rebase onto F1-F4.

Duplicate check (2026-12-25): no RenkuOS open/merged PR on kernel/slab depot; haiku/haiku last ObjectDepot change
7be82c7b76 (2026-12-07, no-wait on free, already in RenkuOS as 379b718489); R5OS nothing. air/OS 55a050aeed (pressure
decay daemon) not taken (separate feature).

## What it fixes
- every object_cache_alloc/free took the depot's shared rw_lock (read) only to keep object_depot_make_empty() out;
- up to 4 CPUs' magazines shared one cache line;
- every free looked the address up in the area hash table under another shared rw_lock (sAreaTableLock);
- object_depot_make_empty() never reset full_count/empty_count, so after a few low-memory events a depot keeps no
  full magazines and every free takes cache->lock (found independently by slab-audit).

## Reviews (pre-PR: three tools; renkuos-pr-review once the draft PR exists)
- renkuos-code-reviewer agent: NO BLOCKERS. Traced all callers (thread context only, previously under an rw_lock),
  nothing sleeps/allocates under a store spinlock (empty_magazine/return_object/alloc_magazine after unlock), lock
  order store -> inner everywhere (make_empty drops each store lock before inner; contains_object ascending), CPU
  migration in store re-looks-up the store, concurrent make_empty safe (each pointer cleared under its lock), all
  _AddArea/_FreeArea under sLock, other sAreaTable readers were already lock-free (boot/KDL), bitmap claim holds for
  block_free/realloc/tracking free (CacheForAddress has no callers), size math x86 256 bits, x86_64 16 KiB, arm64
  8 KiB, KERNEL_TOP no overflow, stores_buffer size/alignment/destroy correct, gcc2 constructs have precedents.
  Note fixed: commit message said "64 instead of 16 bytes per processor" (64-bit only; 8 on 32-bit, plus padding).
- /code-review medium: no important findings.
- ponytail audit (2026-12-25):
  Bugs: none found beyond the reviewers' (none).
  Risk: core allocator, every kernel allocation; a mistake fails boot or corrupts memory. One commit, reverts cleanly
  (no ABI, no on-disk state).
  Scale: the point of it. Cost: per depot 64 B x CPUs (+ up to a cache line) instead of 16 B; 43 cache create sites
  in src, so ~43 x 64 CPUs x 64 B = ~176 KiB worst case on a 64-CPU box; bitmap 16 KiB BSS on x86_64.
  Untested so far: KDEBUG_LEVEL 2 (the default config, PARANOID_KERNEL_FREE: obtain/store FIFO variant and
  object_depot_contains_object() on every free, which now takes ALL store spinlocks + inner with interrupts off;
  before it took the depot rw_lock for WRITE on every free, so still cheaper) is what the running build uses; the
  non-paranoid path (KDEBUG_LEVEL < 2, release builds) needs its own build + run. Also 32-bit, >8 CPUs.
  Slow: nothing new on hot paths; make_empty takes N spinlocks one at a time (rare).
  Lean: verbatim port, no extra code.

## Tests
- VBox (2 vCPUs): build + first boot + sdpbench + 10 min low-memory mix, base vs port: running (sdp-vbox.sh).
- Then: laptop 8 CPUs sdpbench scaling A/B; VM 109 32-bit boot + low-memory soak; VM soak.
- NOTE (2026-12-25): nvmm-audit is changing F2 slab-maintainer-flags (snooze(100 ms) after a failed resize, Slab.cpp)
  and rewording F4. The VBox build and laptop A/B use the old F2 in both base and port (fair); the final soaks must
  re-pick F2/F4 from the fork first.
- VBox run 1 (2026-12-25): both kernels built (base f6e1b7a1, port 8d70a449); NOTHING TESTED. VirtualBox 7.2.24 itself
  crashed (0xc0000005 in VBoxVMM.dll) in the BIOS stage of the guest's shutdown -r, before the base kernel loaded.
  VM restored to stock 3596. Next: sdp-vbox2.sh (same packages, power off + start instead of guest reset).
- Order after that: laptop A/B (8 CPUs; Seagate is an empty BFS disk now, so reboots are safe), then sdp-stack2
  (62b860c7c6 = F1, new F2 c1e99c2061, F3, F4 7bb133c503 + port) on VM 109 32-bit and a soak; a KDEBUG_LEVEL < 2 build.
- VBox runs 2 and 3 (2026-12-25): "base did not come back" was NOT a kernel problem. Cold starts of that VM stall in the
  BIOS (CPU 0 in real mode, cr3 0), stock 3596 too (2 of 2), until the VirtualBox debugger touches a CPU; after that main +
  F1-F4 boots normally. Run 4 (sdp-vbox4.sh) uses that workaround; VBox speed numbers are not usable (poll ~3 k calls/s).
- sdpbench now counts failed calls (none in open; poll 1 or 2 per run, the call the alarm interrupts). Laptop, stock 3596,
  8 CPUs, one quick run: open /dev/null 613 k/s with 1 process, 167 k/s in total with 8 (negative scaling).
- Laptop A/B queued (sdp-lap.sh: stock, base, port, port, base), starts only if both kernels pass on VBox.
- VBox run 4 (2026-12-25): both kernels booted (md5 checked) and ran sdpbench without a panic. The low-memory mix there is
  INCONCLUSIVE: the base kernel did not answer after it, but VirtualBox has no AMD-V on that host (Hyper-V active, NEM
  fallback) and the guest clock lags by minutes. The low-memory soak must run on a Proxmox VM. Laptop A/B started 23:09.
- Laptop A/B (2026-12-25, 8 CPUs, stock, base, port, port, base; one boot each, md5 checked, no panic, checkfs 0 before and
  after, stock restored). Medians of 5 runs, M calls/s, base/base vs port/port:
  poll(4 fds) 1 proc 0.053/0.053 vs 0.054/0.054; 2: 0.087/0.087 vs 0.099/0.098 (+13 %); 4: 0.146/0.145 vs 0.172/0.172 (+18 %);
  8: 0.220/0.220 vs 0.260/0.261 (+18 %); 16: 0.220/0.220 vs 0.261/0.262 (+19 %). stress-ng poll 8: 401/402 k vs 432/436 k (+8 %).
  open+close /dev/null: no change (8 procs 0.171 both), still falls from 0.60 to 0.17 when a 2nd process joins: another lock.
  fork and pipe: within noise. OPEN: stress-ng sock 8 -t 20 ended after 26.6/31.8 s (base) but 37.6/42.0 s (port), same bogo
  ops; checked with 8 runs per boot (sdk-lap.sh, running).
- sock question closed (laptop sdk-lap.sh, 2026-12-25/26 night, 8 runs of stress-ng sock 8 -t 20 per boot: stock, port, base, port, base):
  the slow ending is in every kernel at random, stock and base too (20 to 36 s), port 20 to 50 s; the two slowest runs (50 s) were on the
  port, 16 runs are too few to call that a difference. Bogo ops per run about 12150 (base) vs 12550 (port), +3 %.
  The slow socket teardown is a separate, older problem (on the list).
- DL380 G6 VMs (2026-12-30), build hrev60072+4859 (d3639d9006; of the related fixes it has only #2183, NOT #2181, #2184, #2223, #2224): stock kernel, then the same
  source with this change (merge without conflicts). evidence/g6-x86_64.txt (4 vCPUs, 2 GB) and g6-x86_gcc2h.txt (2 vCPUs, 1.5 GB).
  Each: sdpbench, 5 min mixed stress-ng (poll, pipe, fork, sock, open, dentry, hdd, --verify), then 10 min rounds of it with memory
  nearly full: 1 round on stock, 3 with the change. With the change the lowest free memory was 0 MB in all three rounds on 64-bit and
  2, 0 and 0 MB on 32-bit. No panic, no failed stressor, checkfs exit 0, 0 not allocated, 0 already set, on both VMs and both kernels.
  Speed there is NOT evidence: one run each on nested VMs that share a host. The laptop A/B is the speed evidence.
- Correction (2026-12-30): the line above first said that build had all five related fixes. It has only #2183. Being repeated with the slab
  folder of current main (e684a499df) plus this change.
- Final review (2026-12-30): no code defect. Text fixes: only the count of full magazines limits anything, and what then went back object by
  object were overflowing magazines, not every free; the comment on depot_cpu_store promised more than the layout gives.
- KDEBUG_LEVEL 1 and 0 (2026-12-30, G6 VM, x86_64): both kernels build. Not booted: with a lower level the locks have another layout, so
  the kernel would not match the level 2 add-ons.
- New head 324cf614e5 on main e684a499df (2026-12-30): only the comment and the commit message differ from 4211c809ff.
- Repeat on the G6 VMs (2026-12-30, slab folder = e684a499df plus this change, so with #2181, #2183, #2184, #2223, #2224): x86_64 and
  x86_gcc2h, 5 min normal and 3 low-memory rounds each, lowest free memory 0 MB in every round; no panic, no failed stressor, checkfs clean.
- Release path (PARANOID_KERNEL_MALLOC/FREE 0, x86_64, contains_object not in ObjectDepot.o): same test, same clean result.
- READY since 2026-12-30: /code-review no important findings, dupcheck no duplicates (#2233 touches MemoryManager.cpp, merges cleanly), CI green.
  Needs 2 approvals (high-risk path); DruSatori's approval was for 4211c809ff.
