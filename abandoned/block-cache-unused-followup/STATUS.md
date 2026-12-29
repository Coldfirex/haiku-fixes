# block_cache: free a written unused block in the same pass (#1933 follow-up)

Draft PR #2054 (RenkuOS/Source), branch block-cache-unused-followup = 14985b311f (rebased on main bac79fed01; tests ran on 64fad6cea0, same change). Owner perf-scaling. Promised in #1933 to 12akakor: (1) put a written unused block back at the head of the unused list so RemoveUnusedBlocks() frees it in the same pass; (2) measure the cost of walking dirty blocks under low memory. Earlier history (revio A/B inconclusive, churn A/B found the FAT panic) is in IN-PROGRESS.md and fat-extendfile-flush-deadlock/STATUS.md.

## 2026-12-25: x86_64 A/B on VM 108 (bf2-108), FAT churn + hang workload, FAT fix in both
base = main e23bb95155 + TEST ONLY counters + FAT fix (bf2-base eab62ab44f); fix = + the follow-up 64fad6cea0 (bf2-fix = ff-fix 0c1855e4f0). Same bfs; markers checked in the source; md5 of loaded files checked. 2 runs each of churn 600 s + hang 600 s + revio-ts 120 s on a 4 GiB FAT scratch disk.
Counters (last bcstat line of each run; "skipped dirty" = dirty unused blocks _GetUnusedBlock() walked past, "max" = most in one call, "null" = calls that found no reusable block):
| run | unused written | freed | get calls | skipped dirty | max | null |
|---|---|---|---|---|---|---|
| base1 | 136 | 645763 | 2671 | 88023 | 16 | 35 |
| base2 | 0 | 637326 | 1535 | 523842 | 8333 | 24 |
| fix1 | 0 | 643337 | 1174 | 0 | 0 | 0 |
| fix2 | 0 | 644412 | 2126 | 0 | 0 | 0 |
Earlier runs WITH the follow-up (ff-108, same workload): fix1 written 120, skipped 640, max 8; fix2 written 0, skipped 570985, max 8301, null 26.
Reading: the big "skipped dirty" counts come and go with the run on both kernels (ff-108's follow-up kernel had 570985), so they are not an effect of the follow-up. Written unused blocks are rare on this workload (0-136 per 20 min), so the same-pass free (1) has no measurable effect here, good or bad. All 4 runs: churn passed, vm passed, no panic, no hang, checkfs -c /boot exit 0; revio failures are the end-of-run ftruncate EINTR (IN-PROGRESS item), on both kernels.
Finding for (2): a single _GetUnusedBlock() call can walk past 8333 dirty unused blocks (base2, and ff-108 with the follow-up), and 24-35 calls found nothing reusable. That is the low-memory walk cost the follow-up was to measure; neither kernel changes it.
Evidence: evidence/bf2-108-x86_64-ab.txt.
Next: decide what #2054 should claim. (1) is correct and harmless but unmeasurable on these workloads; the measured cost (2) is the bigger item and would need its own change (e.g. skip the dirty run in _GetUnusedBlock()). Then 32-bit, soak, reviews.

## 2026-12-25: the dirty walk is much worse on 32-bit (VM 109 x86_gcc2, ff-109 runs, follow-up in all kernels)
| run | get calls | skipped dirty | max (found only) | null (walked all, found nothing) | cp copies |
|---|---|---|---|---|---|
| base1 | 118532 | 13684747 | 1280 | 8223 | 337 |
| base2 | 93843 | 20427034 | 6345 | 6353 | 345 |
| fix1 | 369787 | 21091664 | 2123 | 11879 | 26 |
| fix2 | 195040 | 35279059 | 6954 | 14033 | 323 |
On 32-bit the block cache is in a low-resource state much of the time (kernel address space), so every NewBlock() walks the unused list; with FAT metadata churn it holds 13-35 M dirty-block skips per run, under the cache lock. Counter gap: "max" was only updated when a block was found, so the null walks (whole list) were not measured; fixed in the TEST ONLY commit for the reruns (bf3-108 x86_64 timing, ff3-109 32-bit timing).
Candidate fix (for #2054 or its own PR, after the timing): bound the walk in the low-resource NewBlock() path (fall back to allocating) and keep the full walk only for the allocation-failure retry; or keep dirty unused blocks off the list _GetUnusedBlock() walks.

## 2026-12-25: duplicate / fork check for bounding the dirty walk
- Open RenkuOS PRs (pr-watch, all 409): only #2054 touches block_cache.cpp. Peers (nvmm-audit, bfs-reset): no overlap.
- air/OS (airos-works/haiku, block_cache.cpp latest 0f9d9763ea 2026-12-24) and R5OS (r5-operating-system/r5os haiku/): _GetUnusedBlock() still writes a dirty block inline (BlockWriter::WriteBlock with the lock dropped), the race #1933 removed; no walk bound to port. air/OS's 2026-12-24 block cache commits do not touch the unused-list walk. Upstream Haiku is the same as air/OS here.

## 2026-12-25: x86_64 timing of _GetUnusedBlock() (bf3-108, VM 108, FAT churn + hang, FAT fix in all)
TEST ONLY timer around the whole call (system_time, us). base = without the follow-up, fix = with it.
| run | get calls | skipped dirty | max skipped | null | total us | max us (one call, cache lock held) | cp copies |
|---|---|---|---|---|---|---|---|
| base1 | 3775 | 0 | 0 | 0 | 8823 | 452 | 339 |
| base2 | 1075 | 390124 | 8308 | 20 | 4847 | 1458 | 380 |
| fix1 | 992 | 0 | 0 | 0 | 82 | 3 | 424 |
| fix2 | 2111 | 133261 | 8346 | 2 | 1594 | 219 | 355 |
Reading: on x86_64 the walk costs at most ~9 ms per 25-min run in total; the longest single call held the cache lock ~1.5 ms (walking past ~8300 dirty blocks). Not a bottleneck on x86_64. (base1's 452 us max with no dirty skips is probably preemption inside the timed region.) No panic, all churn passed. 32-bit timing (where skips were 40-100x higher) is queued (ff3-109); the bound is only worth doing if 32-bit shows real lock-hold time.
Evidence: evidence/bf3-108-x86_64-timing.txt.

## 2026-12-25: 32-bit timing of _GetUnusedBlock() (ff3-109, VM 109 x86_gcc2, follow-up in both, fix runs only reached the workload)
| run | get calls | skipped dirty | max skipped (incl. null walks) | null | total us | max us |
|---|---|---|---|---|---|---|
| fix1 | 99130 | 18302678 | 6045 | 6102 | 350644 | 559 |
| fix2 | 93388 | 14289168 | 5151 | 5245 | 295612 | 4703 |
(base runs panicked in FAT within a minute, see fat-extendfile STATUS, so no counters.)
Reading: even on 32-bit, with 14-18 M skips per run, the walk holds the cache lock about 0.3 s in total per 24-minute run (~0.02%), longest single call 4.7 ms. Not worth a change: the claim to bound the walk is RELEASED (IN-PROGRESS). The cp outlier of ff-109 fix1 (26 copies) did not repeat (847 / 1264 here).
For #2054 itself: the same-pass free is correct and harmless but has no measurable effect on these workloads. Decision on whether to keep the PR open goes with its reviews; next for it: 32-bit build check, soak, reviews.

## 2026-12-29: CLOSED, not merged (decided by the author)
#2054 was closed with a comment: the change is correct as far as known, but no benefit could be measured (0-136 unused blocks written per 20-minute run on x86_64, same results with and without it). The branch block-cache-unused-followup stays, so it can be reopened if a workload shows the problem.
