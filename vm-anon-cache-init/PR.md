With little free memory, an `mmap()` or `create_area()` can crash the kernel. When an anonymous cache can't be set up for lack of memory, it is deleted again, and its destructor then uses members that were never set.

## What changes

- **The bug:** `VMAnonymousCache::Init()` and `VMAnonymousNoSwapCache::Init()` return early when `VMCache::Init()` fails, before they set their own members. `VMCacheFactory::CreateAnonymousCache()` then deletes the cache.
- **What goes wrong:** `~VMAnonymousCache()` deletes a garbage `fNoSwapPages` pointer and gives back garbage amounts of swap space and memory. `~VMAnonymousNoSwapCache()` gives back a garbage amount of memory.
- **The fix:** both set their members first and call `VMCache::Init()` last. The call then fails with `B_NO_MEMORY`, as intended.
- The vnode, device and null caches are not affected: their destructors don't use anything that `Init()` sets.

Upstream Haiku has the same code in `VMAnonymousCache`.

## Revert plan

Revert the commit. Nothing else depends on it, and nothing on disk and no interface changes.

## How this was tested

- **The crash:** a stress-ng run with little free memory on an x86_64 VM ended in a general protection fault in `Bitmap::~Bitmap()`, called from `CreateAnonymousCache()` with the pointer 0xcccccccccccccccc ([panic](https://github.com/Coldfirex/haiku-fixes/blob/main/vm-anon-cache-init/evidence/original-panic.txt)). That kernel was main d3639d9006 with an unrelated change to the page allocator; these files were the same as on main.
- **Running now:** a [test-only change](https://github.com/Coldfirex/haiku-fixes/blob/main/vm-anon-cache-init/evidence/test-only-injection.diff) makes this allocation fail on demand, and a [small program](https://github.com/Coldfirex/haiku-fixes/blob/main/vm-anon-cache-init/evidence/cachefail.c) creates thousands of areas that way, on kernels with and without this fix. After that comes load with little free memory, and `checkfs`.

**Still to do before this is ready:** the results of that test on x86_64 and x86_gcc2h, and a final review.

Assisted-by: Claude Opus 5.6

🤖 Generated with [Claude Code](https://claude.com/claude-code)
