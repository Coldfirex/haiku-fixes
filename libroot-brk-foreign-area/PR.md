# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: libroot: don't let brk() and sbrk() resize other areas

Target: RenkuOS/Source `main`. 1 commit(s), 1 file changed, 40 insertions(+), 17 deletions(-).
Branch: Coldfirex/Source `libroot-brk-foreign-area`. Part of the stress-ng batch.

### libroot: don't let brk() and sbrk() resize other areas

brk() and sbrk() treated every area that directly follows the app's data segment as part of it: the program break was the end of the last such area, and moving the break resized or deleted it. An area that is only adjacent by chance, such as the runtime loader's debug area, the malloc heap or an mmap() mapping, was therefore resized, handed out as heap, and resized or deleted again when the break went back down. On 32-bit x86, where the space after the data segment is often taken, stress-ng's brk stressor fails: after "sbrk(-page)" the last word below the break no longer holds the value written there ("brk shrink page at ... contains incorrect check value 0x0"). A test that grows and shrinks the break, as the stressor does, loses data in 1 of 3 runs on x86_gcc2, once the break reaches the runtime loader's _rld_debug_ area.

Count only the areas that start within the app image's data, as get_image_info() reports it, which still covers a bss that the runtime loader put in an area of its own. Growing into an area that is not part of the data segment now fails with ENOMEM. This drops the use the file comment allowed, of extending the data segment with create_area().

Linux never moves the break into another mapping (brk() fails if the new break would overlap one). brk() and sbrk() are no longer in POSIX; SUSv2 specifies ENOMEM when "the requested change would allocate more space than allowed".


## How this was tested

stress-ng `brk` (32-bit, x86_gcc2): stock loses data when the break reaches another area (brkcheck 1/3); patched 0/3, sbrk() returns ENOMEM instead. stress-ng brk x3 passes.

Whole batch (this and the other stress-ng fixes): full stress-ng regression (all categories) on x86_64 and x86_gcc2 VMs, no panics, only known failures; laptop (x86_64, real hardware): every stressor alone, 111 random mix rounds, 10 reboots. Built on main 398eb8004 for x86_64 and x86_gcc2.

Assisted-by: Claude Opus 5.5
