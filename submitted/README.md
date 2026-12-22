# Submitted, not merged

Folders here have an open pull request on RenkuOS/Source (or a Gerrit
change). When it is merged, move the folder to `../merged/` and add its
row there; if it is closed without merging, move it to `../abandoned/`.
Not yet submitted: repo root. On hold: `../hold/`.

| Folder | RenkuOS PR | Subject | Notes |
|---|---|---|---|
| http-auth-same-origin | [1459](https://github.com/RenkuOS/Source/pull/1459) | libnetservices: keep request credentials to the URL's origin | services kit audit S3; was held until #1293 merged |
| bfs-aborted-remove | [1572](https://github.com/RenkuOS/Source/pull/1572) | bfs: undo a failed deletion in the VFS, too | laptop assertion 2026-12-17; one mv panics main without any I/O error |
| vnode-free-discard | [1657](https://github.com/RenkuOS/Source/pull/1657) | vfs: free a removed node's pages before the file system removes it | soak (revio/filerace/hdd + copies) hangs /boot: the undertaker waits for a journal held in WaitIfOverQuota(); both archs |
| bfs-log-flush-before-start | [1717](https://github.com/RenkuOS/Source/pull/1717) | bfs: flush the drive cache before moving the log start | resets and soak on x86_64 and x86 gcc2, flush cost on real hardware (about 10 % on deletes) |
| bfs-no-early-block-reuse | [1718](https://github.com/RenkuOS/Source/pull/1718) | bfs: make fsync() durable, and don't reuse freed blocks too early | after 12 hard resets 0 unreadable names (main: 941-1910), 0 files with foreign data (main: up to 377 of 500); depends on #1495, #1563, #1717 |
| bfs-create-entry-cache | [1737](https://github.com/RenkuOS/Source/pull/1737) | bfs: don't cache the ID of a file that wasn't created | racing creates: open() B_ERROR 138-209 per round -> 0-7, bad inode ids -> 0, x86_64 + x86 gcc2, soak clean |
| vfs-entry-cache-stale-hit | [1738](https://github.com/RenkuOS/Source/pull/1738) | vfs: ask the file system when a cached entry's node is gone | open() vs unlink: EBUSY 89-132 and B_BAD_DATA 3-11 per round -> 0, x86_64 + x86 gcc2, soak clean |
| bfs-init-remove-vnode | [1767](https://github.com/RenkuOS/Source/pull/1767) | bfs: don't remove a vnode when creating an inode fails during mkfs | mkfs after a read error panicked (remove_vnode with no fs_volume); bfs_shell read-failure sweep + soak, x86_64 and 32-bit soaks |
| io-scheduler-owner-panic | [1768](https://github.com/RenkuOS/Source/pull/1768) | kernel/device_manager: I/O scheduler owner turns, and no panic when an owner has nothing to start (Haiku #14869) | port of 3 air/OS commits + class-size commit; 32-bit 6/6, emulated USB, laptop USB |
| page-writer-failed-writes | [1774](https://github.com/RenkuOS/Source/pull/1774) | kernel/vm: fail writes when the page writer cannot write anything | part of #1448, stacked on #1593: writers waiting on the page-writer quota get B_IO_ERROR when nothing can be written for 5 s; one log line per failed run; tested x86_64 + 32-bit VM joint runs and 3 physical USB pulls on the laptop |
| file-cache-disable-endless-flush | [1779](https://github.com/RenkuOS/Source/pull/1779) | kernel/vm: report that modified pages could not be written | stacked on #1774: fsync()/msync() report failed write-back (were 0), open(O_NOCACHE) of an unwritable file fails at once instead of looping forever; tested x86_64 + 32-bit VMs, laptop (on main alone), 3 x86_64 truncate soaks |
| bfs-open-trunc-gaplock | [1788](https://github.com/RenkuOS/Source/pull/1788) | bfs: let open(O_TRUNC) wait for the writes in progress | stacked on #1658: pwrite() no longer returns short when another thread opens the file with O_TRUNC; 32-bit, x86_64 and laptop: ~1400-2700 short writes per run -> 0 |
| bfs-no-trim-during-check | [1532](https://github.com/RenkuOS/Source/pull/1532) | bfs: don't wait for the journal in bfs_put_vnode() during a check | stock missed an inode in 9 of 10 checks on VM 109, fixed 0 of 10 |
| bfs-file-map-unaligned | [1492](https://github.com/RenkuOS/Source/pull/1492) | bfs: don't map a file beyond its last block | BFS fuzzing 2026-12-15 |
| bfs-double-indirect-port | [1493](https://github.com/RenkuOS/Source/pull/1493) | bfs: keep the blocks of files in the double indirect range | BFS fuzzing 2026-12-15 |
| bfs-free-cookie-deleted | [1494](https://github.com/RenkuOS/Source/pull/1494) | bfs: do not index an inode removed while it was being closed | BFS fuzzing 2026-12-15 |
| bfs-abort-used-blocks | [1495](https://github.com/RenkuOS/Source/pull/1495) | bfs: restore the used block count and the groups on abort | BFS fuzzing 2026-12-15; updated 2026-12-18 with the group info (fuzz/bfs/abort-group-counters) |
| bfs-superblock-check | [1496](https://github.com/RenkuOS/Source/pull/1496) | bfs: check the super block before using its values | BFS fuzzing 2026-12-15 |
| bfs-block-range | [1498](https://github.com/RenkuOS/Source/pull/1498) | bfs: do not ask the block cache for blocks that are not on the volume | BFS fuzzing 2026-12-15 |
| bfs-allocated-size | [1499](https://github.com/RenkuOS/Source/pull/1499) | bfs: check an inode's data stream sizes when reading the inode | BFS fuzzing 2026-12-15 |
| bfs-inode-small-data | [1500](https://github.com/RenkuOS/Source/pull/1500) | bfs: check an inode's small data items when reading the inode | BFS fuzzing 2026-12-15 |
| bfs-inode-self-run | [1501](https://github.com/RenkuOS/Source/pull/1501) | bfs: an inode's block_run must name the block it is read from | BFS fuzzing 2026-12-15 |
| bfs-btree-node-size | [1503](https://github.com/RenkuOS/Source/pull/1503) | bfs: check the B+tree header sizes before using them | BFS fuzzing 2026-12-15 |
| bfs-btree-walk-bound | [1504](https://github.com/RenkuOS/Source/pull/1504) | bfs: stop B+tree walks that run in a cycle | BFS fuzzing 2026-12-15 |
| bfs-btree-duplicates | [1505](https://github.com/RenkuOS/Source/pull/1505) | bfs: check duplicate fragment links before using them | BFS fuzzing 2026-12-15 |
| bfs-btree-remove-key | [1506](https://github.com/RenkuOS/Source/pull/1506) | bfs: check that a removed B+tree key lies within the node's keys | BFS fuzzing 2026-12-15 |
| bfs-index-tree | [1507](https://github.com/RenkuOS/Source/pull/1507) | bfs: refuse an index that has no B+tree | BFS fuzzing 2026-12-15 |
| bfs-checkblocks-bound | [1508](https://github.com/RenkuOS/Source/pull/1508) | bfs: CheckBlocks() must not read past the allocation groups | BFS fuzzing 2026-12-15 |
| bfs-treecheck-levels | [1509](https://github.com/RenkuOS/Source/pull/1509) | bfs: limit the B+tree levels TreeCheck allocates for | BFS fuzzing 2026-12-15 |
| bfs-reserved-repair | [1510](https://github.com/RenkuOS/Source/pull/1510) | bfs: reserve only the free blocks when repairing the reserved area | BFS fuzzing 2026-12-15 |
| bfs-visitor-vnode-refs | [1511](https://github.com/RenkuOS/Source/pull/1511) | bfs: put on the walker's stack only nodes it holds a reference to | BFS fuzzing 2026-12-15 |
| bfs-visitor-dir-cycle | [1512](https://github.com/RenkuOS/Source/pull/1512) | bfs: do not walk a directory twice in FileSystemVisitor | BFS fuzzing 2026-12-15 |
| scsi-lun-nonzero | [1613](https://github.com/RenkuOS/Source/pull/1613) | scsi: find and use devices at LUNs other than 0 | virtio-scsi disks not found, TODO 2026-12-14 |
| bfs-index-stale-entry | [1614](https://github.com/RenkuOS/Source/pull/1614) | bfs: remove a stale size or last_modified index entry by its value | crash with a growing file open: size query finds a wrong or unrelated file |
| bfs-read-growing-write | [1658](https://github.com/RenkuOS/Source/pull/1658) | bfs: don't let reads see a file's new blocks before they are filled | BFS fuzzing: read() returned deleted data during a growing write; ftruncate growth lost writes |
| vfs-image-io | [1666](https://github.com/RenkuOS/Source/pull/1666) | kernel/fs: fix stack overflow and deadlock with volumes in image files | BFS fuzzing: double fault on fsync of a fragmented file in an image; scsi notifier deadlock in bfs_io (both archs) |
| vfs-fd-position-lock | [1679](https://github.com/RenkuOS/Source/pull/1679) | kernel/fs: give each write through a shared descriptor its own position | shared-fd fuzzing: forked writers / threads on one descriptor lost about 5 of 6 lines |
| bfs-append-atomic | [1680](https://github.com/RenkuOS/Source/pull/1680) | bfs: don't let two O_APPEND writes land at the same end of the file | shared-fd fuzzing: writers with their own O_APPEND descriptors lost about 5 of 6 lines |
| bfs-attr-read-gap | [1681](https://github.com/RenkuOS/Source/pull/1681) | bfs: let attribute reads wait for a write that grows the attribute | BFS fuzzing: reads of a growing attribute returned old or deleted data (stacked on #1658) |
| bfs-small-data-rename | [1710](https://github.com/RenkuOS/Source/pull/1710) | bfs: move several attributes out of the inode when one is not enough | BFS fuzzing: renaming a file with many small attributes to a long name failed ("General system error") |
| file-cache-short-read | [1711](https://github.com/RenkuOS/Source/pull/1711) | file_cache: don't return old memory when a file is shortened during a read | read() returned old physical memory when another team shortened the file during the read |
| bfs-index-key-length | [1732](https://github.com/RenkuOS/Source/pull/1732) | bfs: let attributes that are too short for their index be removed | the key-length check asked for on #994; also short attributes in the inode couldn't be removed ("Invalid Argument") since #715 |
| bfs-check-report-entry | [1682](https://github.com/RenkuOS/Source/pull/1682) | bfs: report a directory entry that can't be opened under its own name | hard-reset testing: checkfs named unreadable entries after the next file, or not at all |
| drivesetup-keyboard | [1786](https://github.com/RenkuOS/Source/pull/1786) | DriveSetup: make the partition dialogs work from the keyboard | user request: first install with a dead mouse; also Haiku #17231 |
| tunnel-delete-while-open | [1792](https://github.com/RenkuOS/Source/pull/1792) | tunnel: survive deleting an interface whose device file is open | found with packetdrill: closing/opening /dev/tun/N after the interface is deleted panics (module unloaded); x86_64 + x86 gcc2, 300-cycle stress |
| net-consumer-before-queue | [1793](https://github.com/RenkuOS/Source/pull/1793) | network/stack: stop the consumer thread before freeing its queue | interface deleted under receive load panics (destroyed mutex); found with #1792's stress; x86_64 + x86 gcc2 |
| net-route-source-address | [1794](https://github.com/RenkuOS/Source/pull/1794) | network/stack: give a route the address on its gateway's subnet | routes got the first IPv4 address: source 0.0.0.0 with an unconfigured first address (packetdrill udp_client hang) or the wrong subnet; x86_64 + x86 gcc2 |
