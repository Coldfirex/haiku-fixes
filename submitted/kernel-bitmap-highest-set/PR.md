# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: kernel/util: fix Bitmap::GetHighestSet() on a bitmap with no bit set

Target: RenkuOS/Source `main`. 1 commit(s), 2 files changed, 51 insertions(+), 1 deletion(-).
Branch: Coldfirex/Source `kernel-bitmap-highest-set`. Part of the stress-ng batch.

### kernel/util: fix Bitmap::GetHighestSet() on a bitmap with no bit set

GetHighestSet() walked down the elements with an unsigned index, so "i >= 0" was always true and "i < 0" never: on a bitmap without any bit set it read on below fBits[0] until it found a non-zero word. Usually that returned a wrong index (some heap word before the array); when the array started a page and the page before it was not mapped, it caused a kernel page fault.

VMAnonymousCache::SetCanSwapPages() calls it after munlock() clears pages, to free fNoSwapPages once no page is locked any more, so a program that unlocked all of its locked memory could panic the kernel:

```
PANIC: vm_page_fault: unhandled page fault in kernel space at
  0xffffffffa1b8fff8, ip 0xffffffff8013880c
BKernel::Bitmap::GetHighestSet const() + 0x1c
user_set_memory_swappable(void const*, unsigned long, bool) + 0x28d
... _kern_munlock (stress-ng)
```

(fBits started at 0xffffffffa1b90000.) Otherwise the wrong result kept fNoSwapPages allocated, and the pages it covered unswappable.

Use a signed index. The same code is in Haiku.

Found with stress-ng 0.21.04: running "vm vm-addr vm-segv vma bigheap brk env madvise" (2 instances, 30 s each) panicked an x86_64 VM in "madvise" 2 of 2 times; with this change, 2 of 2 runs of the sequence and further mlock, mlockmany and madvise runs passed without a panic. BitmapTest gains GetHighestSet() tests for an empty bitmap, one whose set bits were all cleared, and bits in different elements.


## Revert plan

Revert a152344. Nothing else depends on it.

## How this was tested

BitmapTest unit tests (empty, all cleared, multi-element), run on an x86_64 VM: `jam -q libkernelutilstest.so UnitTester`, then `UnitTester BitmapTest` in generated/tests/haiku/x86_64/haiku/unittests (with `LIBRARY_PATH=$PWD/lib:/boot/system/lib`). With this change all 7 BitmapTest cases pass; with the old Bitmap.cpp, GetHighestSet_Empty and GetHighestSet_AllCleared fail (they get -25 and -188 instead of -1). Was found as a panic in stress-ng `madvise`/`mlock` on VM 108; none since.

Whole batch (this and the other stress-ng fixes): full stress-ng regression (all categories) on x86_64 and x86_gcc2 VMs, no panics, only known failures; laptop (x86_64, real hardware): every stressor alone, 111 random mix rounds, 10 reboots. Built on main 398eb8004 for x86_64 and x86_gcc2.

Assisted-by: Claude Opus 5.5
