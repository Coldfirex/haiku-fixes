# kernel/util: fix Bitmap::GetHighestSet() on a bitmap with no bit set

Commit message(s), which give the problem, the stress-ng test, POSIX and Linux/FreeBSD behaviour, and the test evidence:

## kernel/util: fix Bitmap::GetHighestSet() on a bitmap with no bit set

GetHighestSet() walked down the elements with an unsigned index, so
"i >= 0" was always true and "i < 0" never: on a bitmap without any bit
set it read on below fBits[0] until it found a non-zero word. Usually
that returned a wrong index (some heap word before the array); when the
array started a page and the page before it was not mapped, it caused a
kernel page fault.

VMAnonymousCache::SetCanSwapPages() calls it after munlock() clears
pages, to free fNoSwapPages once no page is locked any more, so a
program that unlocked all of its locked memory could panic the kernel:

  PANIC: vm_page_fault: unhandled page fault in kernel space at
    0xffffffffa1b8fff8, ip 0xffffffff8013880c
  BKernel::Bitmap::GetHighestSet const() + 0x1c
  user_set_memory_swappable(void const*, unsigned long, bool) + 0x28d
  ... _kern_munlock (stress-ng)

(fBits started at 0xffffffffa1b90000.) Otherwise the wrong result
kept fNoSwapPages allocated, and the pages it covered unswappable.

Use a signed index. The same code is in Haiku.

Found with stress-ng 0.21.04: running "vm vm-addr vm-segv vma bigheap
brk env madvise" (2 instances, 30 s each) panicked an x86_64 VM in
"madvise" 2 of 2 times; with this change, 2 of 2 runs of the sequence
and further mlock, mlockmany and madvise runs passed without a panic.
BitmapTest gains GetHighestSet() tests for an empty bitmap, one whose
set bits were all cleared, and bits in different elements.


