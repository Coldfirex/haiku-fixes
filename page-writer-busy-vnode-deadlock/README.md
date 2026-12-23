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

## Update 2026-12-16 02:40: page-writer-unwritable-rest breaks the circle
perf-scaling owns this; its patch set is hf page-writer-unwritable-rest. It had
the same kind of hang on stock main (--revio on /boot/home), so neither our
changes nor an image are needed. Soak on VM 109 (kernel c95e3026c6 + image-file
fix, 180 s per load):
| kernel | --iomix 2 loads | hangs |
| without the two page writer patches (a08ec21d) | 4 | 2 |
| with them (868c642b) | 3 | 0, all 8 loads finished, checkfs clean |
The second hang has the call trace of the boot disk's page writer
(109-second-hang-bt.txt): _PageWriter -> AcquireUnreferencedStoreRef ->
get_vnode -> dprintf. Step 2 above is confirmed.

## Update 2026-12-22: the fix is #1657, not #1593
nvmm-audit saw this circle again on VM 108 (x86_64, main 4e920a21cf + #1511 + #1613, 9 BFS volumes under load, 2
hangs in 3 runs): the merged #1593 (page-writer-unwritable-rest) alone does not break it. That tree lacked
#1657 (vnode-free-discard, perf-scaling's, merged 2026-12-23), whose KDL shows the same three parts (journal held in WaitIfOverQuota,
undertaker in bfs_remove_vnode -> Transaction::Start, page writer B_BUSY on removed nodes); #1657 is the fix. AirOS
breaks it with a timeout on the file_cache WaitIfOverQuota instead. No separate fix planned here; nvmm-audit runs the
many-disks load with #1657 as more evidence.
