# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: kernel/vm: don't let unlock_memory_etc() take a range still being wired

Target: RenkuOS/Source `main`. 1 commit(s), 3 files changed, 17 insertions(+), 4 deletions(-).
Branch: Coldfirex/Source `kernel-vm-mlock-wired-range-race`. Part of the stress-ng batch.

### kernel/vm: don't let unlock_memory_etc() take a range still being wired

unlock_memory_etc() finds the wired range to remove by base, size and writable alone (VMArea::Unwire(base, size, writable)). lock_memory_etc() adds its range before it wires the pages and drops all locks whenever it has to fault a page in. If another thread calls unlock_memory_etc() for the same range meanwhile, it can take the first thread's range instead of its own: it removes it, sets range->area to NULL and frees it. The first thread then reads range->area after vm_soft_fault() and panics in vm_area_get_locked_cache() (NULL on x86_64, freed memory on x86), and the second thread's own range stays on the area for good, so a later munmap() of the range waits forever.

mlock() and munlock() both go through user_set_memory_swappable(), which calls lock_memory_etc() and unlock_memory_etc() for the range, so two threads that mlock()/munlock() the same pages while they are not mapped are enough. stress-ng --madvise does this (with MADV_FREE dropping the pages) and panics within seconds:

```
PANIC: vm_page_fault: unhandled page fault in kernel space at 0x50
  vm_area_get_locked_cache + 0x30
  lock_memory_etc + 0x3dd
  user_set_memory_swappable + 0x175
```

Mark a range as being wired while lock_memory_etc() walks its pages, and make Unwire(base, size, writable) skip such ranges. A caller of unlock_memory_etc() always balances a completed lock_memory_etc(), so a complete matching range always exists, and complete ranges with the same attributes are interchangeable.

POSIX mlock()/munlock() locks do not nest and munlock() unlocks the range whatever other threads do; concurrent calls on one range must not crash. Linux keeps no per-call range (VM_LOCKED on the VMA, under mmap_lock). FreeBSD's vm_map_wire() marks the entries MAP_ENTRY_IN_TRANSITION while it faults pages in, and vm_map_unwire() waits for or skips such entries, the same idea as here.


## Revert plan

Revert a50e757 (and the test commit efeb91d with it, since the test panics a kernel without the fix). Nothing else depends on the `wiringInProgress` flag.

## How this was tested

stress-ng `madvise` panic (vm_area_get_locked_cache on a freed range). New mlockrace reproducer (4 threads mlock/munlock, 1 thread madvise MADV_FREE): stock panics in run 1; patched mlockrace x10, madvise 10/10, mlock 3/3 clean on VM 108; D (VM/memory) category clean on VM 109.

Whole batch (this and the other stress-ng fixes): full stress-ng regression (all categories) on x86_64 and x86_gcc2 VMs, no panics, only known failures; laptop (x86_64, real hardware): every stressor alone, 111 random mix rounds, 10 reboots. Built on main 398eb8004 for x86_64 and x86_gcc2.

Assisted-by: Claude Opus 5.5
