# vfs: two unmount deadlocks when a disk is removed

Part of #1448.

## Problem

Removing a disk while it is being used or unmounted could hang the VFS
for good. `sMountOpLock` is global, so after that nothing could be
mounted or unmounted anymore, and shutdown hung too. Both cases were
seen in KDL on x86_64 when a USB disk was pulled during a copy:

1. `fs_unmount()` kept a reference to the mount point's root vnode
   while it waited for `sMountOpLock`. The forced unmount started by the
   device manager holds that lock and waits until all vnode references
   are gone, including that one.
2. `fs_mount()` and `fs_unmount()` took `sMountOpLock` and then the
   disk device lock. Removing a disk takes them the other way round
   (device locked, then unmount). Both holders were seen in 2 of 2
   rounds.

## Fix

- Commit 1: check that the path is a mount point while we hold the
  reference, then keep only the mount ID. If the volume is gone by the
  time we get the lock, return an error instead of calling `panic()`.
- Commit 2: lock the device first in both functions. `fs_unmount()`
  drops `sMountOpLock`, locks the device and looks the volume up again.
  `fs_mount()` refuses a removed device. If a file device it just
  created was mounted by someone else in the meantime, the other volume
  now owns it and deletes it when it is unmounted.

Haiku has the same code.

## Revert plan

Revert the two commits (only `vfs.cpp`); commit 2 can also be reverted
alone. Nothing else depends on them. After a revert, pulling a disk
during an unmount can again hang all mounts and unmounts.

## How this was tested

- x86_64 (VM 108, EHCI usb-storage removed with `device_del` during a
  copy): 5 of 5 unplugs clean, 3 of them with an unmount running
  (before: 2 of 2 stuck); 3600 image mounts; two threads mounting one
  image get only "busy" refusals.
- x86_gcc2 (VM 109): 5 of 5 unplugs clean (3 with an unmount running),
  1200 image mounts, no panic; soak 6 x 300 s, 572 copies, 0 bad.
- The tested builds also held the other #1448 fixes; the loaded kernel
  was checked by md5 before every round.

## Known limits

- Not tested alone, only together with the other #1448 fixes.
- An unmount that loses the race to a forced unmount now returns
  "Invalid Argument" (seen once), where it used to hang.
- After quick mount/unmount loops an empty "trash" folder can stay in
  the mount point (4 of 4 runs patched, 0 of 2 stock). Probably Tracker;
  not proven either way.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
