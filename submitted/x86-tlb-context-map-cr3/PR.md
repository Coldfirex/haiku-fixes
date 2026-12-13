Title: kernel/x86: pass the map's page directory as TLB invalidation context
Branch: x86-tlb-context-map-cr3

When a user address space is changed from another address space, the CPUs that run it skip the TLB invalidation, and keep stale entries for the pages that were unmapped.

Since 3214eedc80 ("kernel/x86: Avoid unnecessary TLB invalidations"), `arch_cpu_invalidate_tlb_list()` and `arch_cpu_user_tlb_invalidate()` do nothing unless the CPU's CR3 equals the context sent with the ICI, so that CPUs that switched to another address space meanwhile skip the work. `X86VMTranslationMap::Flush()` passes `x86_read_cr3()` as the context: the CR3 of the CPU doing the flush, not the page directory of the map being flushed. The two only match when a team changes its own mappings. They differ when:

- the page daemon (kernel team) clears accessed flags of, or unmaps, pages mapped in user teams (`vm_clear_page_mapping_accessed_flags()`, `vm_remove_all_page_mappings()`); this happens all the time, also on an idle system;
- a team truncates a file that another team has mapped (`VMCache::Resize()` -> `vm_remove_all_page_mappings()`, then `vm_page_free()`);
- anything else that unmaps pages of a team from a different team or a kernel thread.

In those cases every CPU in `active_on_cpus` compares its CR3 (the map's page directory) with the flushing CPU's CR3, finds them different, and skips. A stale TLB entry survives until that CPU loads another CR3, which a switch between threads of the same team does not do. Meanwhile the page can be freed and handed out again, and accessed flags cleared by the page daemon are not set again on access, so in-use pages look idle.

This change passes the map's own page directory (`PagingStructures()->pgdir_phys`, which is what the CPUs running the map have in CR3) as the context. CPUs that switched away still skip, as 3214eedc80 intends. The kernel map's flushes broadcast with context 0 and are not affected. The 32-bit and PAE maps share `X86VMTranslationMap::Flush()`, so the fix covers them too.

Haiku master has the same code.

## Revert plan

Revert the commit. Nothing else depends on it. Without it, CPUs again skip invalidations of the maps they run when the flush comes from another address space.

## How this was tested

On a Dell XPS 15 9560 (Intel i7-7700HQ, 8 logical CPUs), using the RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18) with its kernel replaced. Both kernels had a test-only commit (not part of this change) that logs, at every power of two:

- on the flushing CPU: a flush of a user map from a CPU whose CR3 is not the map's, while other CPUs run the map ("foreign flush");
- on a receiving CPU: an invalidation skipped because its CR3 is not the context ("skip"), with both values.

Before (main f3139561f5 plus an unrelated SMP fix, plus the logging), right after boot, idle:

```
tlbtest: foreign flush #16 of map cr3 0xfe64000 from cr3 0x1332000 by page daemon, 1 pages
tlbtest: list skip #16: context 0x1332000 own cr3 0xbfd2000
tlbtest: list skip #32: context 0x1332000 own cr3 0xfe64000
tlbtest: foreign flush #32 of map cr3 0xbfd2000 from cr3 0x1332000 by page daemon, 1 pages
```

0x1332000 is the kernel team's page directory: CPUs running the maps 0xfe64000 and 0xbfd2000 skipped invalidations of those very maps because the page daemon sent its own CR3. A test where one team truncates a file another team has mapped and is reading on another CPU gave the same:

```
tlbtest: foreign flush #128 of map cr3 0xbfd6000 from cr3 0xbfdc000 by tlbstale, 1 pages
tlbtest: list skip #128: context 0xbfdc000 own cr3 0xbfd6000
```

After (main f3139561f5 plus this change, plus the logging), same sequence: the foreign flushes still happen, but every skip has the map's page directory as context and comes from a CPU that runs something else, for example `list skip #8: context 0x1017b000 own cr3 0x1332000`. Skips with the flushing CPU's CR3 as context: 6 logged lines (32 or more skips) in the boot before, none after. Fewer skips overall (#8 after the same tests against #128 before).

The truncate test's reader faulted promptly on both kernels (another flush cleared its TLB first), so it did not show stale data; the logs above show the skipped invalidations themselves. A priority/wake-up test and a CPU-share test under load ran normally on the fixed kernel.

32-bit: `kernel_x86` builds with gcc2 on an x86_gcc2 hybrid system, no warnings in the changed file.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
