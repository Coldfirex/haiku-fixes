<!-- DRAFT 2026-12-20, not posted. Branch bfs-init-remove-vnode: e0875e1f84 on main 5e6e94a9e7. Rows filled (t195, t194). Before posting: the stress/soak campaign
(fs rule). Merge after #1592. -->
bfs: don't remove a vnode when creating an inode fails during mkfs

Merge after #1592: without it, mkfs after a read error no longer panics but hangs (see below).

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

With this change alone, such an mkfs then hangs for good in `block_cache_delete()` (from `DeviceOpener::~DeviceOpener()`), because the block cache never ends the busy state of the block whose read failed. #1592 fixes that; with both, mkfs fails with an error ("General system error") and the system stays usable.

## Found by / Standard / Other systems

- **Found by:** a test that initialized a virtio-scsi disk on x86 gcc2 after reading past the end of the disk. On the 2732 build that read made `scsi_periph` fall back to 6 byte commands (fixed on main by 2267f98fa8), so the next read above 1 GiB failed, and mkfs panicked the kernel. The tests below use that `scsi_periph` deliberately to get a read error during mkfs.
- **Standard:** none for mkfs; an I/O error should fail the operation, as it does everywhere else in BFS.
- **Other systems:** on Linux, BSD and macOS the mkfs tools run in user space and fail with the error. Haiku, AirOS and R5OS have the same `~InodeAllocator()` as RenkuOS.

## Revert plan

Revert the commit; nothing depends on it and nothing on disk changes. A failed mkfs then panics the kernel again.

## How this was tested

Kernel from main 76688df9fd + #1592, BFS from the same tree with and without this commit (x86 gcc2 built on the VM, x86_64 on a separate build VM); the md5 of the loaded kernel, BFS, `scsi_periph` and SCSI bus manager was checked after each restart. A serial log was kept on the VM host.

| | without the change | with the change |
|---|---|---|
| x86 gcc2 VM: mkfs after a read error (2732 `scsi_periph`) | kernel panic (page fault in `remove_vnode()`) | mkfs exits 1 ("General system error"), system keeps running, no panic in the serial log |
| x86_64 VM: the same | kernel panic | mkfs exits 1 ("General system error"), system keeps running, no panic in the serial log |
| x86 gcc2 / x86_64: mkfs, 2 x 256 MiB written, remount, md5, `checkfs -c` (main `scsi_periph`) | | x86 gcc2: mkfs ok, md5 same, `checkfs` exit 0 (virtio-scsi and AHCI); x86_64: the same |

The x86 gcc2 I/O row ran on the kernel from main without #1592, the x86_64 one with it; no read error occurs there.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
