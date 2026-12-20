<!-- READY 2026-12-20: branch vm-free-page-tables-r1 6b2d712204 on main fbc6824e22, all rows filled (t200, t201, t202, t204). -->
kernel/vm: free the page tables of an unmapped user area

On x86_64, the page tables of a user address space are freed only when the team exits. A program that maps and unmaps memory in a loop wires new page tables until it exits, and can wire all of the RAM. On a laptop with 32 GB, `stress-ng --iomix` wired everything in 66 minutes and the system hung (KDL `page_stats`: 8233220 wired pages, 2 modified, 21 threads waiting for pages).

Why: user areas are placed at a random address up to 512 GB from the base (`kMaxRandomize`), so nearly every new area needs a new page table (2 MB range) and often a new page directory (1 GB range). `munmap()` clears the entries but keeps the tables. stress-ng's iomix `rd_wr_mmap` worker maps, writes, msyncs and unmaps 128 single pages every 0.1 s, which leaks about 1.45 pages per mapping.

The OOM killer (#1107) does not help here: it ranks teams by the memory of the caches they map, and page tables are not counted, so it cannot pick the team that holds them.

When an area of a user address space is deleted, cut or shrunk, the translation map now frees the tables of that range that map nothing anymore: a new `VMTranslationMap::FreeUnusedPagingStructures()`, implemented for x86_64. Each table is freed only after its entry in the table above was cleared and every CPU running the map has flushed an address it covered (`INVLPG` also drops the paging-structure caches), so no CPU can still walk into a page that is reused. The address space is write-locked at all callers, which keeps page faults out. Kernel tables are never touched. Other architectures keep the tables as before; on 32-bit x86, areas are randomized within 8 MB only, so the tables are reused anyway.

## Found by / Standard / Other systems

- **Found by:** hunting a laptop hang under stress-ng `--iomix` with a slow USB disk; memory samples showed "used" growing ~600 MB/min while every team stayed near 1 GB, and KDL showed the pages wired. A small test (map, write, msync, unmap 64000 single pages) wired 362 MB, but only 3 pages when it reused one fixed address.
- **Standard:** POSIX `munmap()` removes the mappings and says nothing about page tables; how long they are kept is up to the system.
- **Other systems:** Linux frees page tables at `munmap()` (`free_pgtables()`); FreeBSD frees a page-table page when its last entry goes (`pmap_unwire_ptp()`). Haiku has the same code as RenkuOS (tables freed only in `~X86VMTranslationMap64Bit()`).

## Revert plan

Revert the commit; nothing depends on it and nothing outside the kernel changes. Page tables are then kept until a team exits again.

## How this was tested

| | without the change | with the change |
|---|---|---|
| Laptop (x86_64, 32 GB): map + write + msync + unmap 64000 single pages, anonymous shared / private | +363 MB / +362 MB wired until exit | +1 / -128 pages |
| Same at one fixed address | +3 pages | 0 |
| Laptop: `stress-ng --iomix 2` 600 s on a USB disk, memory every 30 s | +425 MB after 30 s, +5984 MB after 9.5 min, freed at exit | +18 MB after 30 s, +21 MB after 9.5 min |
| Laptop: 14 stress-ng stressors 60 s each (mmap, mmapmany, madvise, vm, brk, stack, mmapaddr, mmapfixed, mprotect, fork, mremap, mmapfork, munmap, exec) + `checkfs` | all pass, checkfs 0 | all pass, checkfs 0, no panic or assert |
| x86_64 VM (4 GB): race test (16 threads map/write/check/unmap single pages in one 2 MB range, plus fork), 10 min | 0 errors | 0 errors |
| x86_64 VM: the single-page test | +362 MB | 0 |
| x86_64 VM: `stress-ng --iomix 2` | out of memory after about 3 minutes (stopped at 700 MB free) | 1 hour, +6 to +28 MB, 3.9 GB free throughout; `checkfs` 0 |
| x86_64 VM: the 14 stressors + `checkfs` | killed around the test's memory watchdog stops: mmap (started as iomix was stopped), mmapmany (at 92 MB free), madvise and vm right after it; the rest pass; `checkfs` 0 | mmapmany stopped by the watchdog at 4.8 MB free (it maps until `mmap()` fails, which takes all of a 4 GB VM; on the 32 GB laptop it passes with both kernels), and madvise and vm, started within the same second; the rest pass; `checkfs` 0, no panic |
| x86 gcc2 VM: build, race test, single-page test, iomix 10 min, stressors, `checkfs` | no leak (+0 MB), all pass | builds without warnings; the same results |
| Laptop, this commit rebased on main fbc6824e22: single-page test, iomix 600 s, the 14 stressors, `checkfs` | | 0 pages; +3 to +19 MB; all pass; `checkfs` 0, no panic |

VMs: x86_64 (stock 2732 with the kernel from main 76688df9fd, without and with this commit) and x86 gcc2 (both kernels built on the VM from the same commit); a serial log was kept on the VM host, with no panic. On x86 gcc2, areas are randomized within 8 MB, so the tables are reused and nothing leaks even without the change; the run checks that the shared code still builds and behaves.

Laptop: Dell XPS 15 9560 (x86_64, 32 GB), stock build 3092 with the kernel from main 76688df9fd + #1592 (without) and + this commit (with); loaded md5s checked after each restart. (#1592 only changes how the block cache ends a failed read, which these tests do not hit; the VM runs use main without it as the "without" kernel.) mremap, mmapfork, munmap and exec are skipped by stress-ng on RenkuOS with both kernels.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
