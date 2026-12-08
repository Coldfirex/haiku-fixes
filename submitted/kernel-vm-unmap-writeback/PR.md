# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: kernel/vm: write back only the unmapped area's modified pages

Target: RenkuOS/Source `main`. 1 commit(s), 3 files changed, 20 insertions(+), 5 deletions(-).
Branch: Coldfirex/Source `kernel-vm-unmap-writeback`. Part of the stress-ng batch.

### kernel/vm: write back only the unmapped area's modified pages

delete_area() wrote back a non-temporary cache with WriteModified(), which scans every page of the whole cache and, for each page that is not in the modified queue, asks the translation map of every one of its mappings whether it was written (vm_test_map_modification()). With many mappings of one file that is O(pages * mappings) per munmap(), and O(n^2) to unmap them all: 32768 shared mappings of one page took 107 s to munmap() and 104 s when the process exited without unmapping.

UnmapArea() has already moved the area's modified flags into its pages. So write back only the area's range, and only pages already marked modified (new markedOnly parameter of vm_page_write_modified_page_range()). Pages still mapped elsewhere are written when those mappings go, or by the page writer.

Found with stress-ng 0.21.04 msyncmany/mmapmany (hangs past their 30 s timeout). With this change the 32768-mapping case takes 0.13 s to munmap() and 0.2 s on exit. Durability: write through a shared mapping, munmap(), hard reset: 64 of 64 pages on disk, 3 of 3 runs, the same as the stock kernel.


## How this was tested

stress-ng `msyncmany`/`mmapmany` hang: a 32768-page msync test went from 107 s to 0.13 s. Durability (data written through a mapping survives unmap + reboot) 3/3. Side effect on the laptop: `/bin/true` x2000 12% faster, as process exit no longer scans whole library file caches.

Whole batch (this and the other stress-ng fixes): full stress-ng regression (all categories) on x86_64 and x86_gcc2 VMs, no panics, only known failures; laptop (x86_64, real hardware): every stressor alone, 111 random mix rounds, 10 reboots. Built on main 398eb8004 for x86_64 and x86_gcc2.

Assisted-by: Claude Opus 5.5
