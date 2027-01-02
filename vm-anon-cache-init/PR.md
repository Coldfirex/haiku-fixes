With little free memory, an `mmap()` or `create_area()` can crash the kernel. When a cache can't be set up for lack of memory, it is deleted again, and the destructors are not prepared for that.

## What changes

- **When it happens:** `VMCache::Init()` fails when there is no memory for the `VMCacheRef`. The `VMCacheFactory` methods then delete the cache.
- **First bug, anonymous caches:** `VMAnonymousCache::Init()` and `VMAnonymousNoSwapCache::Init()` return at that point, before they set their own members. `~VMAnonymousCache()` then deletes a garbage `fNoSwapPages` pointer and gives back garbage amounts of swap space and memory. `~VMAnonymousNoSwapCache()` gives back a garbage amount of memory.
- **Second bug, all cache types:** `VMCache::Init()` leaves the reference count at 1, and `~VMCache()` asserts that it is 0. Kernels built with `KDEBUG`, the default, panic there.
- **The fix:** the anonymous caches set their members first and call `VMCache::Init()` last. `VMCache::Init()` resets the reference count when it fails. The caller then gets `B_NO_MEMORY`, as intended.

Upstream Haiku has the same code.

## Revert plan

Revert the commit. Nothing else depends on it, and nothing on disk and no interface changes.

## How this was tested

- **The first bug:** a stress-ng run with little free memory on an x86_64 VM ended in a general protection fault in `Bitmap::~Bitmap()`, called from `CreateAnonymousCache()` with the pointer 0xcccccccccccccccc ([panic](https://github.com/Coldfirex/haiku-fixes/blob/main/vm-anon-cache-init/evidence/original-panic.txt)). That kernel was main d3639d9006 with an unrelated change to the page allocator; these files were the same as on main.
- **The second bug:** a review found it by reading the code. The same kind of stress-ng run then hit it on a kernel with the first version of this PR, which did not fix it ([panic](https://github.com/Coldfirex/haiku-fixes/blob/main/vm-anon-cache-init/evidence/first-version-panic.txt)).
- **Forced failures:** a [test-only change](https://github.com/Coldfirex/haiku-fixes/blob/main/vm-anon-cache-init/evidence/test-only-injection.diff) makes this allocation fail on demand, and a [small program](https://github.com/Coldfirex/haiku-fixes/blob/main/vm-anon-cache-init/evidence/cftest.c) creates unswappable areas, swappable areas and files that way, on x86_64 and x86_gcc2h VMs ([x86_64 log](https://github.com/Coldfirex/haiku-fixes/blob/main/vm-anon-cache-init/evidence/forced-failures-x86_64.txt), [x86_gcc2h log](https://github.com/Coldfirex/haiku-fixes/blob/main/vm-anon-cache-init/evidence/forced-failures-x86_gcc2h.txt)). Main panics on the first failure, and so does the first version of this PR, both for areas and for files. With this version all failures were refused with "no memory" (90,000 on x86_64, 108,500 on x86_gcc2h), areas created afterwards work, and free memory was within 250 KiB of what it had been after 2000 failures in a row.
- **Load with little free memory:** two rounds of stress-ng (fork, vfork, mmap, vm, fault, brk, stack, hdd, dentry), 15 minutes each, on both VMs, while another program took the free memory down to 0 MB and the forced failures went on. All stressors passed, no panic. `checkfs` afterwards found no errors on x86_gcc2h. On x86_64 it found no errors either; the 1936 blocks it says could be freed are also reported on an untouched install of the same build.
- **Real hardware:** a laptop (i7-7700HQ, 8 threads, 32 GB, NVMe) with this change and the forced failures on main bec45c8f90 ([log](https://github.com/Coldfirex/haiku-fixes/blob/main/vm-anon-cache-init/evidence/laptop-x86_64.txt)). All 26,033 forced failures were refused, and areas created afterwards work. Then five 1-minute rounds of stress-ng (fork, pthread, mutex, mmap, fault, dentry) passed, with no panic and no `checkfs` errors. This was a light load with plenty of free memory; the runs with little free memory were on the VMs only.

Assisted-by: Claude Opus 5.6

🤖 Generated with [Claude Code](https://claude.com/claude-code)
