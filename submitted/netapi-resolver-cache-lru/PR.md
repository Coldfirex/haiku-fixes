# libnetapi: make the resolver cache really LRU

`BNetworkAddressResolver::Resolve()` keeps up to 256 results and drops item 0 when it is full. On a cache hit it is meant to move the entry to the end of the list (the comment says "This entry is now the MRU"), so that item 0 is the least recently used. It moved the entry to `CountItems()`, one past the last index, which `BList::MoveItem()` refuses as out of range. The entry stayed where it was, and the cache dropped entries in the order they were added (FIFO): a name looked up all the time was dropped again after every 256 other new lookups.

This change moves the entry to `CountItems() - 1`, the last index. It is the only such call in the tree. Haiku master has the same line.

Found during the libnetapi audit (audit item 4); it waited for #1211, which changed the same loop.

## Revert plan

One commit, one line in src/kits/network/libnetapi/NetworkAddressResolver.cpp: `git revert` it. Nothing depends on it; reverting brings back the FIFO order.

## How this was tested

`lrutest` fills the cache with 256 entries (127.0.0.1 on ports 1-256, no DNS), looks up port 1 again (a hit), then adds port 257, which forces one eviction. LRU must then drop port 2 and keep port 1; FIFO drops port 1. It tells the two apart by comparing the resolver objects returned, while keeping references so a pointer can't be reused. Each library was built from the same exported sources and chosen through LIBRARY_PATH; nothing was installed.

| | installed | stock (main) | this change |
|---|---|---|---|
| x86_64, gcc 15 (VM) | FIFO | FIFO | LRU |
| x86_gcc2 hybrid, gcc2 (VM) | FIFO | FIFO | LRU |
| x86_gcc2 hybrid, x86 gcc 15 via setarch (VM) | FIFO | FIFO | LRU |

The audit's resolver concurrency test (16 threads resolving 600 numeric names for 90 s, so entries are evicted while others are used, every answer checked) gave 0 wrong answers and no crash with stock and with this change on all three, about 236 000-320 000 lookups per run. Exported symbols of the stock-built and fixed-built libraries are identical.

Assisted-by: Claude Opus 5.5
