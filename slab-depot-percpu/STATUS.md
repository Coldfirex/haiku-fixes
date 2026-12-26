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
