# libroot: don't let brk() and sbrk() resize other areas

Found by stress-ng `brk` on 32-bit x86 (x86_gcc2): "brk shrink page at ... contains incorrect check value 0x0".

brk()/sbrk() took every area directly following the data segment as part of it, so an area that is adjacent by
chance (runtime loader `_rld_debug_`, malloc heap, an mmap() mapping) was resized, handed out as heap and resized or
deleted again. The fix counts only areas that start inside the app image's data (get_image_info data/data_size, which
covers a separate bss area); growing into anything else fails with ENOMEM.

- Linux: brk() never moves the break into another mapping (fails with ENOMEM).
- brk/sbrk are not in POSIX.1-2001+; SUSv2: ENOMEM when "the requested change would allocate more space than allowed".
- Reproducer: brkcheck.c (build with `setarch x86 gcc` on x86_gcc2).
