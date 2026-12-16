# BFS: after a crash, files can hold other files' data or share blocks (suspected reuse of blocks freed in an uncommitted transaction)

Two sightings on 2026-12-07, both after an unclean stop. Recorded for the BFS work (ticket 15585 effort); not investigated yet.

1. Laptop (real NVMe, stock 2027 base): forced power-off during an NVMe hang (no #956/#1020 yet). checkfs -c afterwards:
   33 files "has blocks already set" (cross-linked, all files written in the previous hours), 1 unreadable inode
   ("Bad data", a .git directory), 30305 leaked blocks. The first forced reset an hour earlier left the volume clean.
   Evidence: scratchpad t15585/laphang (checkfs-after-reset2.txt, NOTES.md).
2. VM 108 (Proxmox snapshot without vmstate = crash image of the running disk): ~/t15585/all/pkg/x-all/.PackageInfo was
   rewritten with sed -i (new file + rename; old file's blocks freed) and a 2.3 MB kernel was copied, seconds before the
   snapshot. After the rollback the file had its OLD mtime (20:08) and size, but its content was binary garbage. The old
   inode was restored by journal replay, while its data blocks had already been reused (probably by the kernel copy).

Hypothesis: BFS's block allocator can hand out blocks freed by a transaction that has not reached the disk yet. If the
system crashes before that transaction commits, replay restores the old file, which still points at those blocks: the
contents are lost (2), or two files end up owning the same blocks (1). ext4/jbd2 never reuses blocks freed in an
uncommitted transaction (it keeps them until the commit). XFS keeps such extents "busy" in the same way. Check:
BlockAllocator::Free / Allocate vs the Journal transaction state in src/add-ons/kernel/file_systems/bfs.

Test idea: in a VM, loop { rewrite a file with sed -i; copy a large file; } and snapshot/reset at random points, then
checkfs -c and compare contents; with the stock bfs and with a "busy until commit" allocator.
Workaround in my scripts: sync before every Proxmox snapshot.

## Confirmed byte for byte (perf-scaling, 2026-12-15, VM 108, x86_64)

Kernel main 4641666a1f + page-writer-unwritable-rest, stock bfs of that build,
/boot on BFS. A build job ran `git checkout` (writes a new .git/index, frees
the old one) and `git fetch diag.bundle` (writes a small pack). Within minutes
the VM was stopped in the kernel debugger and hard reset.

After the reset the old .git/index was back, with its old dates, one extent
(249, 26694, 1504) and no finding from `checkfs -c /boot`, but git reported
"bad signature". Its first blocks hold the fetched pack: bytes 2048 and 4096
of the pack in diag.bundle are at offsets 0 and 2048 of the index (32 bytes
compared at each). diag.bundle itself, copied to the VM just before, was gone.

So blocks freed by the checkout were given to the pack and written before the
transaction that freed them had reached the disk; losing it brought the old
file back with the new file's data. checkfs cannot see this.

## Fix exists, not submitted
hf bfs-fsync-durable, the "deferred frees" commit: freed blocks cannot be
allocated again before the transaction that frees them is in the log. Order
(bfs-submission-plan.md): bfs-journal-replay-races and
bfs-log-flush-before-start first, then deferred frees + batch allocations +
fsync gating. The git index case above is a test for it: stock must fail,
the fix must not.
