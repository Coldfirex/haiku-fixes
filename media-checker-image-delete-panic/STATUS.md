# media-checker-image-delete-panic (deleting a mounted disk image crashes the kernel)

Owner perf-scaling (4b00da), taken over from bfs-reset on 2026-12-27. No code yet.

- Seen once by bfs-reset on 2026-12-22 (VM 110). REPRODUCED 2026-12-27 on stock 4281, x86_64 VM, on the first real try (evidence/): make a BFS image, restart,
  `mount -t bfs image /mnt; rm image`. Page fault at 0x0 in KPartition::UninitializeContents() + 0xc3, thread "media checker".
  The restart matters: right after mkfs the image is still registered, then mount() does not own the device, and deleting the image only unmounts it.
- The later tries of that run did not mount anything and don't count.
- Existing fix: air/OS 1d1d53625e (jmgasper, 2026-12-25, KPartition.cpp, 5 lines). Its explanation fits the trace: the forced unmount also removes the file device,
  which uninitializes the partition a second time. Not tested here. Port with credit or own fix: asked the user.
- RenkuOS #1916 (DruSatori, open, changes requested) covers this case, by reading (65511f885b), NOT tested yet: _CheckMediaStatus() unmounts the volumes with the device
  unlocked, that unmount removes the file device, and the media checker then skips the obsolete device instead of uninitializing it again.
  So no fix of our own and no port of the air/OS commit for now. Next: run the same test with #1916.

## 2026-12-27: #1916 fixes it
- Same test (make an image, restart, mount, delete the image), x86_64 VM, one boot per try: stock 4281 panicked in 3 of 3 tries; with #1916 (65511f885b) 0 of 5,
  and the volume was unmounted as it should be. Output: evidence/pr1916-vs-stock.txt.
- So no fix of our own. Left: tell #1916 about this result, and check again when it is merged. Not tested on 32-bit.
