# kernel/fs: do not free a vnode in the I/O notifier

## Problem

All writes to a disk can stop for good when a file is deleted while I/O to it is in flight. Seen with BFS under stress-ng (revio, filerace, hdd) and file copies, on x86_gcc2 and x86_64, also on current main:

1. a writer holds the BFS journal lock in `Inode::WriteAt()` and waits for I/O: for a write or a gap fill (`vfs_write_pages()` / `vfs_read_pages()` -> `IORequest::Wait()`), or for the page writer in `ModifiedPageQueue::WaitIfOverQuota()`;
2. that I/O (or the page writer's) is reported finished by the I/O scheduler's notifier thread ("scsi notifier");
3. the notifier thread runs the BFS finished hook for another request, which puts the node's last reference: `put_vnode()` -> `free_vnode()` -> `bfs_remove_vnode()` -> `Transaction::Start()`, and waits for the journal lock of 1.

`bfs_io()` keeps a reference to the node until the I/O is finished. If the file was removed meanwhile, that is the last one, and `put_vnode()` from a file system frees the node at once, in the calling thread: here the notifier, which then no longer reports any I/O.

## Fix

Add `put_vnode_async()`. It drops a reference like `put_vnode()`, but if it was the last one, the vnode undertaker frees the node, as it already does for references dropped from outside a file system. Use it in the I/O finished hooks of bfs and fat, the only ones in the tree that put a node.

## ABI impact

New exported function `put_vnode_async()` in `headers/os/drivers/fs_interface.h` (documented in `fs_interface.dox`; added to the fs_shell wrapper and the userlandfs emulation). Nothing existing changes. A file system add-on that uses it needs a kernel that has it.

## Found by / Standard / Other systems

- Found by: a 20-minute load (stress-ng revio + filerace on a scratch disk and /boot, plus copies) on x86_gcc2; deadlock after about 8 minutes, kernel debugger stacks of all three threads. Seen again on x86_64 with current main.
- Standard: none; internal kernel behaviour.
- Other systems: Haiku has the same code. Linux and FreeBSD also put off the final release when it would run in the wrong context:
  - Linux `fput()` (fs/file_table.c, `__fput_deferred()`): when the last reference to a file goes in interrupt context or in a kernel thread, `__fput()` is not called there. The file goes on `delayed_fput_list` and a work item releases it later.
  - FreeBSD `vput_final()` (sys/kern/vfs_subr.c): when the vnode lock cannot be taken as expected, `vdefer_inactive()` marks the vnode `VI_DEFINACT` and leaves `VOP_INACTIVE()` to the syncer ("inactive processing gets deferred to the syncer").

## Depends on

#1657 (free a removed node's pages before the file system removes it): merge that one first. This change hands more frees to the vnode undertaker; without #1657 the undertaker can wait for the BFS journal while a writer that holds it waits for the page writer, which cannot write that node's pages. #1593 (merged) covers the page writer side of the same circle.

## Revert plan

Revert the one commit. The two hooks go back to `put_vnode()`; nothing else uses `put_vnode_async()`.

## How this was tested

Every changed file was checked by md5 against the loaded one before each run.

- **Reproduction on current main**, x86_64 VM: main 41e3a916cf + #1495 + #1657 + #1772, stress-ng filerace on a BFS scratch disk and /boot: hung after about 5 minutes, the notifier thread in `iterative_io_finished_hook()` -> `put_vnode()` -> `bfs_remove_vnode()` waiting for the journal, held by a writer in `vfs_write_pages()` -> `IORequest::Wait()`. The same circle on main 4e920a21cf with #1657 (gap fill, `vfs_read_pages()`).
- **Reproduction, x86_gcc2** (VM, spinning disk): stress-ng `--revio` + `--filerace` on a 4 GiB scratch BFS and on /boot, plus copies with checksums, 20 minutes. Without this change: deadlock after about 8 minutes. With it, the same load 3 x 1200 s: no deadlock, no panic, `checkfs -c` of both disks exit 0.
- **x86_64 A/B**, VM, main 4e920a21cf + #1495 + #1657 + #1772 + a block cache fix, stress-ng filerace, hdd, metadata and mmap loads on a scratch BFS and /boot, 3 runs each: no hang, no panic, `checkfs -c` exit 0 on both builds (this load hangs main about once in five runs).
- **Real hardware**, laptop (x86_64, NVMe boot disk, BFS partition of a USB hard disk), the same load, 2 runs with this change: no hang, no panic, `checkfs -c` exit 0 on both volumes. Also in the laptop build used for #1572: 30 minutes of stress-ng and copies, no panic.
- **FAT**: x86_64 6 x 600 s soak with the scratch disk as FAT32 (stress-ng revio, filerace, hdd, metadata, mmap, vm; copies with checksums), with and without this change: every stressor passed, no bad copy, no panic. x86_gcc2: 2 runs with #1593 passed.
- **Unmount right after deleting files under write**, x86_64, 60 rounds each on BFS and FAT: the first unmount is sometimes refused as busy, with and without this change alike, and the next try works; no damaged or leftover file, `checkfs -c` clean. So the queued node does not make unmount fail.
- **Soak on current main**, x86_64 VM: main b2f4bd0324 + #1495 + #1657 + #1772 + this change, the same loads, 3 runs to the end: no hang, no panic, `checkfs -c` exit 0 on both volumes; every bad copy was "No space left on device".
- Builds: x86_64 and x86_gcc2 kernel, bfs and fat with no new warnings; on x86_gcc2 also `bfs_shell`, `fat_shell`, `userlandfs_server` and `libuserlandfs_haiku_kernel.so` (changed files compiled, no new warnings).

## Known limits

- Only the finished hooks are changed. Other places where a file system puts the last reference of a removed node while a lock is held that a writer can wait on are not covered.
