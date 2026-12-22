When creating an inode fails while BFS initializes a volume (`mkfs -t bfs`, or DriveSetup's Initialize), the kernel panics instead of the initialization failing (stack trace shortened):

```
PANIC: vm_page_fault: unhandled page fault in kernel space at 0x0, ip 0x801111ff
Thread 425 "mkfs" running on CPU 0
  <kernel_x86> remove_vnode + 0x2f
  <bfs> InodeAllocator::~InodeAllocator() + 0x8c
  <bfs> Inode::Create(Transaction&, Inode*, char const*, ...)
  <bfs> Volume::Initialize(int32: 42, char const*: "io190", uint32: 2048, ...)
  <bfs> bfs_initialize(...)
  <kernel_x86> BPrivate::DiskDevice::KFileSystem::Initialize(...)
  <kernel_x86> _user_initialize_partition + 0x3e7
```

`~InodeAllocator()` cleans up an inode whose creation failed and calls `remove_vnode(volume->FSVolume(), id)`. While a volume is initialized it is not mounted: its `fs_volume` is NULL (that is what `Volume::IsInitializing()` tests), and the VFS dereferences it. `InodeAllocator::New()` and `Keep()` already skip `new_vnode()` and `publish_vnode()` in that state, so there is no vnode to remove. The destructor now skips `remove_vnode()` the same way; everything else it undoes (the inode's block, the listeners) is unchanged.

Any read or write error while mkfs creates the root directory or the index directories leads here, for example a USB disk that fails during the initialization.

Before #1592 (now merged), such an mkfs then hung for good in `block_cache_delete()` (from `DeviceOpener::~DeviceOpener()`), because the block cache never ended the busy state of the block whose read failed. On main, with this change, mkfs fails with an error ("General system error") and the system stays usable.

## Update after review (2026-12-22)

Rebased on main 88374a7ef7, which has #1656: a new inode no longer registers the abort listener that panicked ("transaction %d aborted, inode %p still around!") when a later step of mkfs failed, so that panic is gone on this base (12akakor's first point).

A test that failed each block access of a kernel mkfs in turn (a test-only hook, not part of this PR) found two more ways for a failed inode creation to go wrong; both are fixed in two new commits:
- `bfs: fail creating an inode whose block could not be had`: when the constructor of a new inode could not get its block, it left the inode data uninitialized, and `InodeAllocator::New()` went on with it. The data is now cleared first, and `New()` fails when the magic is not set; the allocator then frees the block, as it does when `new_vnode()` fails.
- `bfs: fail creating an inode that could not be written`: `Inode::Create()` ignored what `InodeAllocator::Keep()` returned, so when writing the new inode failed, the allocator freed it and `Create()` still returned it: mkfs crashed in `Volume::CreateVolumeID()`, and on a mounted volume `bfs_create()` would get the same freed inode. `Create()` now returns the error; the caller's aborted transaction takes back the directory and index entries, as for the other errors there.

Tested with kernel and BFS from main 88374a7ef7 plus these three commits (each build proven loaded by its md5):
- x86 gcc2 VM (built on the VM) and x86_64 VM: with the test hook, each of the 44 block accesses of a mkfs on a 4 GiB disk made to fail in turn, 3 times each (132 runs): 93 failed with an error as expected ("I/O error", "Out of memory", "General system error"), 39 succeeded; every volume that mkfs made mounted and passed `checkfs -c`; then a full mkfs, copy, unmount: `checkfs -c` exit 0. No panic on either architecture.
- Real hardware (Dell XPS 15 9560, USB hard disk), without the hook: 8 cycles of mkfs (block size 1, 2, 4, 8 KiB, twice each), copy `/boot/system/apps` (202 files), unmount, mount, compare every file, `checkfs -c`: all identical, `checkfs` exit 0 every time, no panic (12akakor's second point).

## Found by / Standard / Other systems

- **Found by:** a test that initialized a virtio-scsi disk on x86 gcc2 after reading past the end of the disk. On the 2732 build that read made `scsi_periph` fall back to 6 byte commands (fixed on main by 2267f98fa8), so the next read above 1 GiB failed, and mkfs panicked the kernel. The tests below use that `scsi_periph` deliberately to get a read error during mkfs.
- **Standard:** none for mkfs; an I/O error should fail the operation, as it does everywhere else in BFS.
- **Other systems:** on Linux, BSD and macOS the mkfs tools run in user space and fail with the error. Haiku, AirOS and R5OS have the same `~InodeAllocator()` as RenkuOS.

## Revert plan

Revert the three commits (or the PR); nothing depends on them and nothing on disk changes. A failed mkfs then panics the kernel again, and a failed inode creation can again use uninitialized or freed inode data.

## How this was tested

Kernel from main 76688df9fd + #1592, BFS from the same tree with and without this commit (x86 gcc2 built on the VM, x86_64 on a separate build VM); the md5 of the loaded kernel, BFS, `scsi_periph` and SCSI bus manager was checked after each restart. A serial log was kept on the VM host.

| | without the change | with the change |
|---|---|---|
| x86 gcc2 VM: mkfs after a read error (2732 `scsi_periph`) | kernel panic (page fault in `remove_vnode()`) | mkfs exits 1 ("General system error"), system keeps running, no panic in the serial log |
| x86_64 VM: the same | kernel panic | mkfs exits 1 ("General system error"), system keeps running, no panic in the serial log |
| x86 gcc2 / x86_64: mkfs, 2 x 256 MiB written, remount, md5, `checkfs -c` (main `scsi_periph`) | | x86 gcc2: mkfs ok, md5 same, `checkfs` exit 0 (virtio-scsi and AHCI); x86_64: the same |

The x86 gcc2 I/O row ran on the kernel from main without #1592, the x86_64 one with it; no read error occurs there.

Then, for the stress and soak runs, kernel and BFS from main 1c67d1c1fa (with #1592) and BFS with this commit:

| | without the change | with the change |
|---|---|---|
| `bfs_shell` (BFS in user space, x86_64), each read of a fresh mkfs on a 32 MiB image made to fail in turn (a test-only hook in fs_shell, whose block cache was also made to return the error like the kernel's instead of panicking) | the 2nd to 6th read failing: mkfs hangs (5 of 5, stopped there) | every read failing: mkfs exits with "Initializing volume failed"; repeated 3 more times, no hang or crash |
| `bfs_shell`: 300 cycles of mkfs, copy 2 files, delete one, remount, `checkfs`, read back and compare | | 0 problems |
| x86_64 VM (4 GiB virtio-scsi disk): 40 cycles of mkfs (block size 1, 2, 4, 8 KiB in turn), copy `/boot/system/apps`, remount, compare, `checkfs -c`; then the write/fsync/truncate test and `stress-ng --hdd 2 --hdd-opts fsync`, 10 min each | | 0 problems in the cycles, `checkfs` 0 after each run, no panic in the serial log |
| x86 gcc2 VM (4 GiB virtio-scsi disk): the same, with the cycles first | | 0 problems in the cycles, `checkfs` 0 after each run, no panic in the serial log |

On x86 gcc2 the kernel also carried #1758 and a fix for Haiku #14869 ("no more requests for owner"): main's 32-bit kernel alone panicked under the write/fsync/truncate test in both runs, with the assertion #1758 fixes, before BFS was exercised. Neither touches BFS.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)

