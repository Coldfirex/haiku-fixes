# kernel/fs: do not free a vnode in the I/O notifier

## Problem

All writes to a disk can stop for good when a file is deleted while I/O to it
is in flight. Seen with BFS under stress-ng revio + filerace and file copies,
on x86_gcc2 and x86_64:

1. a writer holds the BFS journal lock in `Inode::WriteAt()` and waits in
   `ModifiedPageQueue::WaitIfOverQuota()` for the page writer;
2. the page writer waits for its writes to be reported finished;
3. the thread that reports finished I/O ("scsi notifier") runs the BFS
   finished hook, which puts the node's last reference: `put_vnode()` ->
   `free_vnode()` -> `bfs_remove_vnode()` -> `Transaction::Start()`, and
   waits for the journal lock of 1.

`bfs_io()` keeps a reference to the node until the I/O is finished. If the
file was removed meanwhile, that is the last one, and `put_vnode()` from a
file system frees the node at once, in the calling thread.

## Fix

Add `put_vnode_async()`. It drops a reference like `put_vnode()`, but if it
was the last one, the vnode undertaker frees the node, as it already does for
references dropped from outside a file system. Use it in the I/O finished
hooks of bfs and fat, the only ones in the tree that put a node.

## ABI impact

New exported function `put_vnode_async()` in `headers/os/drivers/fs_interface.h`
(documented in `fs_interface.dox`; added to the fs_shell wrapper and the
userlandfs emulation). Nothing existing changes. A file system add-on that
uses it needs a kernel that has it.

## Found by / Standard / Other systems

- Found by: a 20-minute load (stress-ng revio + filerace on a scratch disk
  and /boot, plus copies) on x86_gcc2; deadlock after about 8 minutes, kernel
  debugger stacks of all three threads.
- Standard: none; internal kernel behaviour.
- Other systems: Haiku has the same code. Linux and FreeBSD also put off
  the final release when it would run in the wrong context:
  - Linux `fput()` (fs/file_table.c, `__fput_deferred()`): when the last
    reference to a file goes in interrupt context or in a kernel thread,
    `__fput()` is not called there. The file goes on `delayed_fput_list`
    and a work item releases it later.
  - FreeBSD `vput_final()` (sys/kern/vfs_subr.c): when the vnode lock
    cannot be taken as expected, `vdefer_inactive()` marks the vnode
    `VI_DEFINACT` and leaves `VOP_INACTIVE()` to the syncer ("inactive
    processing gets deferred to the syncer").

## Depends on

#1593 (page writer rests when it can write nothing): merge that one first.
This change lets the vnode undertaker free more nodes. Without #1593, a
write that holds the BFS journal and waits for the page writer quota can
block the undertaker on the journal while the page writer cannot write
that node's pages. This circle happens on main without either change; a
32-bit FAT soak with this change but without #1593 hit it after 15 minutes.
Every run below included #1593, except the x86_64 FAT soak.

## Revert plan

Revert the one commit. The two hooks go back to `put_vnode()`; nothing else
uses `put_vnode_async()`.

## How this was tested

VM builds were installed over nightly hrev60072_2732, the laptop build over
hrev60072_3092; the md5 of every changed file was checked against the loaded
one before each run.

- **Reproduction, x86_gcc2** (VM, spinning disk): stress-ng `--revio` +
  `--filerace` on a 4 GiB scratch BFS and on /boot, plus copies with
  checksums, 20 minutes. Without this change: deadlock after about 8 minutes,
  all three threads as described above in the kernel debugger. With it, the
  same load 3 x 1200 s: no deadlock, no panic, `checkfs -c` of both disks
  exit 0 (0 blocks not allocated, 0 already set).
- **x86_64** (VM, SSD): the same load 3 x 1200 s after a 30-minute soak: no
  deadlock, no panic, `checkfs -c` exit 0.
- **FAT, x86_64**: 6 x 600 s soak with the scratch disk as FAT32 (stress-ng
  revio, filerace, hdd, dentry/rename/unlink/dir, mmap, vm; copies with
  checksums on both disks), on main + #1615 + #1657 + #1592 + #1686 and other
  FAT fixes not yet submitted, without #1593. With and without this change:
  every stressor passed, no bad copy (1642 and 1790 copies), no panic, file
  the same after remount, `checkfs -c /boot` exit 0 before and after. This
  load does not hit the race; it shows FAT works with the new put.
- **FAT, x86_gcc2**: TBD (running).
- **Unmount right after deleting files under write**, x86_64, 60 rounds each
  on BFS and FAT: the first unmount is sometimes refused as busy (BFS 7 times
  with, 7 without; FAT 14 with, 10 without), and the next try works; no
  damaged or leftover file, `checkfs -c` clean. So the queued node does not
  make unmount fail.
- **Real hardware**: this commit, unchanged, was in the laptop build used for
  #1572 (x86_64, NVMe boot disk, 2 TB USB disk with BFS): 30 minutes of
  stress-ng and copies, 364 copies, none bad, no panic, `checkfs -c` without
  an error.
- Builds: x86_64 and x86_gcc2 kernel, bfs and fat with no new warnings;
  fs_shell and userlandfs: TBD on x86_gcc2 (built on x86_64).

## Known limits

- Only the finished hooks are changed. Other places where a file system puts
  the last reference of a removed node while a lock is held that a writer can
  wait on are not covered.
