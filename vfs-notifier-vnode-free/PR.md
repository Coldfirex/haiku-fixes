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

## Revert plan

Revert the one commit. The two hooks go back to `put_vnode()`; nothing else
uses `put_vnode_async()`.

## How this was tested

TBD: summary of STATUS.md (32-bit 3 x 1200 s load, x86_64 soak, laptop), the
FAT soak with #1615, both checkfs -c outputs.

## Known limits

- Only the finished hooks are changed. Other places where a file system puts
  the last reference of a removed node while a lock is held that a writer can
  wait on are not covered.
