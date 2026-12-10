# Pull request description

Title: ShowImage: fix use-after-free of a freshly loaded cache entry

Target: RenkuOS/Source `main`.
Branch: Coldfirex/Source `showimage-cache-race`.

ShowImage's image loader threads can hand a window an image that has already been freed.

ImageCache::_QueueWorkerThread() calls _RetrieveImage(), which adds the new entry to the cache, purges the oldest entries if the cache is too large, and returns with the cache lock released. The worker then locks again and calls _NotifyListeners(), which sends the entry's bitmap to the waiting windows and acquires their references. In between, another loader thread can add its own image and purge this entry as the oldest one: the CacheEntry is deleted, and with the cache's (last) reference, its bitmap. The first worker then reads the freed entry and sends the window pointers to freed memory.

ShowImage runs up to one loader per CPU minus one and preloads the next two and the previous image, so this needs the cache to be over its limit (10 images, or a fifth of the memory) and two other images to finish in that window, e.g. when flipping through a folder of large pictures. With a delay added between the two steps and the guarded debug heap it shows right away:

```
debug_server: Thread 4960 of .../ShowImage ... entered the debugger: Debugger call: `thread 4960 tried accessing address 0x20377eabff0 which is not allocated
  _ZN8BMessage9AddStringEPKcRK7BString + 0x1
  _ZN10ImageCache16_NotifyListenersEP10CacheEntryP10QueueEntry + 0x4d
  _ZN10ImageCache18_QueueWorkerThreadEPv + 0x155
```

The fix adds the entry to the cache in the same locked section as the notification (new _AddToCache(), the code moved out of _RetrieveImage() unchanged). The new entry is the newest one and the purge keeps at least two entries, so it is never purged itself, and by the time the lock is released the windows hold their references. Haiku has the same code.

## How this was tested

Dell XPS 15 9560 laptop, x86_64. ShowImage from main and from this branch, both with the same test-only instrumentation (not part of this PR): a 300 ms snooze between _RetrieveImage() and locking again, and the cache limited to 2 entries so that every load purges. Run under the guarded heap (`LD_PRELOAD=libroot_debug.so MALLOC_DEBUG=g`), on a folder of 40 JPEGs (1809 × 2000 and 3617 × 4000), going forward through all of them and back, one image every 0.4 s.

| | rounds | crashes |
|---|---|---|
| main | 3 | 3 (use-after-free in _NotifyListeners(), above, in every round) |
| this PR | 3 | 0, ended on the first image again each time |

Without the instrumentation, opening and browsing images works as before.

Built on x86_64 and x86_gcc2.

Assisted-by: Claude Opus 5.5
