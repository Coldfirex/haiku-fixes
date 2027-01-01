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
- **Under way, no results yet:** a [test-only change](https://github.com/Coldfirex/haiku-fixes/blob/main/vm-anon-cache-init/evidence/test-only-injection.diff) makes this allocation fail on demand, and a [small program](https://github.com/Coldfirex/haiku-fixes/blob/main/vm-anon-cache-init/evidence/cachefail.c) creates areas and files that way. It runs on main, on the first version of this PR, and on this version. After that comes load with little free memory, and `checkfs`.

**Still to do before this is ready:** the results of that test on x86_64 and x86_gcc2h, a run on real hardware, and a final review.

Assisted-by: Claude Opus 5.6

🤖 Generated with [Claude Code](https://claude.com/claude-code)
