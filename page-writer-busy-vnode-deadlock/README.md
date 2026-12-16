# Deadlock: page writer, vnode undertaker and a BFS write over the quota

Seen 2026-12-16 about 01:33, VM 109 (x86 gcc2 hybrid, kernel c95e3026c6 + the
two vfs_request_io.cpp commits, bfs = main + 20 fixes), during stress-ng
--iomix 2 in an image volume (imgsoak.sh). No ssh, page writer at 100% of one
CPU, log full of "vnode 3:... is busy!". The circle is on the boot volume
(mount 3), not on the image; nobody waits in vfs_request_io.cpp and both scsi
notifiers are idle.

1. syslog_daemon (91) holds "bfs journal" of /boot: bfs_write -> Inode::WriteAt
   -> cache_io -> ModifiedPageQueue::WaitIfOverQuota(): waits for pages to be
   written.
2. The page writer of the boot disk (55, running) gets its vnode with
   VMVnodeCache::AcquireUnreferencedStoreRef() -> get_vnode(): busy, prints
   "vnode ... is busy!", tries again.
3. The vnode undertaker (16) is freeing such a vnode: free_vnode ->
   bfs_remove_vnode -> Transaction::Start: waits for the journal held by 1.
   Two stress-ng threads wait for it too.
The call trace of 55 was not taken (running); step 2 is from the log and from
the same code path in page writer 23311. That the busy vnodes are the ones the
undertaker frees is a conclusion, not looked up.

Related: perf-scaling's vfs-notifier-vnode-free (same lock holder in
WaitIfOverQuota(), there the scsi notifier frees the vnode). Giving the free to
the undertaker leads to this circle instead.
To do: reproduce without our changes and without an image; fix ideas: don't
wait for the quota with the journal locked.
