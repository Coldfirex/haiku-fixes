# media-checker-image-delete-panic (deleting a mounted disk image crashes the kernel)

Owner perf-scaling (4b00da), taken over from bfs-reset on 2026-12-27. No code yet.

- Seen once by bfs-reset on 2026-12-22 (VM 110). REPRODUCED 2026-12-27 on stock 4281, x86_64 VM, on the first real try (evidence/): make a BFS image, restart,
  `mount -t bfs image /mnt; rm image`. Page fault at 0x0 in KPartition::UninitializeContents() + 0xc3, thread "media checker".
  The restart matters: right after mkfs the image is still registered, then mount() does not own the device, and deleting the image only unmounts it.
- The later tries of that run did not mount anything and don't count.
- Existing fix: air/OS 1d1d53625e (jmgasper, 2026-12-25, KPartition.cpp, 5 lines). Its explanation fits the trace: the forced unmount also removes the file device,
  which uninitializes the partition a second time. Not tested here. Port with credit or own fix: asked the user.
- RenkuOS PRs: none found; #1916 (open) unmounts the volumes before the device is removed or uninitialized, to be checked whether that covers this case.
