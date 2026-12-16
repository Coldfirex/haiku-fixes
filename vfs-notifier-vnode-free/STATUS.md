# I/O notifier thread frees a deleted file, and deadlocks on the BFS journal

Status: found 2026-12-15 (perf-scaling), cause proven, fix not written yet.

## What happened
VM 108 (x86_64, main 4641666a1f + page-writer-unwritable-rest, kernel
64fa6bcf), third run of the two-disk test (stress-ng revio 1 + filerace 2 and
file copies on each disk; the 4 GiB scratch disk was full). All writes to the
scratch disk stopped for good; /boot kept working. Kernel debugger output:
kdl-session.txt.

1. Thread 848 (stress-ng) holds "bfs journal" (holder shown by `mutex`). It is
   in Inode::WriteAt() for a write that grows the file, and waits in
   file_cache_write() -> ModifiedPageQueue::WaitIfOverQuota().
2. Thread 50 "scsi notifier 1" waits for the same lock:
   IOSchedulerSimple::_RequestNotifier -> IORequest::NotifyFinished ->
   do_iterative_fd_io_finish -> bfs iterative_io_finished_hook -> put_vnode
   -> free_vnode -> bfs_remove_vnode -> Transaction::Start -> Journal::Lock.
3. The page writer of the disk, fsync() and sync wait for requests whose
   children are finished ("No error"), but only thread 50 can report that.

So the queue can never shrink. 14 more stress-ng threads and the vnode
undertaker wait for the journal, too.

## Cause
bfs_io() takes a reference to the vnode, and the finished hook puts it. If the
file was deleted meanwhile, that is the last one. put_vnode() passes
reenter = true, so dec_vnode_ref_count() frees the vnode in the calling thread
instead of leaving it to the vnode undertaker.

Not caused by page-writer-unwritable-rest. Not the same as finding Z
(fuzz/bfs/image-io-deadlock: inode lock, next iteration started in the
notifier), but the same rule is broken: the notifier must not wait for a lock
whose holder may wait for I/O.

## Other systems
Read 2026-12-15: Haiku master, air/OS master and R5OS main have the same hook
and the same dec_vnode_ref_count(). btrfs, exfat, fat, iso9660 and udf have a
finished hook as well; whether each puts a vnode: to check.
RenkuOS PR search (iterative_io_finished_hook, put_vnode deadlock, notifier
deadlock journal, vnode undertaker): only #1311 and #1361 (both ours), neither
changes this.

## Plan
Let the last put of a finished I/O request go to the vnode undertaker. Where:
to decide (a put_vnode() variant for the hooks, or the VFS holding the
reference in do_iterative_fd_io()). put_vnode() itself must keep freeing at
once for callers inside a transaction. Then: reproduce on main, soak with the
fix, both architectures. Overlaps with #1311 (dec_vnode_ref_count).
