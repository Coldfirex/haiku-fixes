# Submitted, not merged

Folders here have an open pull request on RenkuOS/Source (or a Gerrit
change). When it is merged, move the folder to `../merged/` and add its
row there; if it is closed without merging, move it to `../abandoned/`.
Not yet submitted: repo root. On hold: `../hold/`.

| Folder | RenkuOS PR | Subject | Notes |
|---|---|---|---|
| http-auth-same-origin | [1459](https://github.com/RenkuOS/Source/pull/1459) | libnetservices: keep request credentials to the URL's origin | services kit audit S3; was held until #1293 merged |
| registrar-stale-gui-context | [1433](https://github.com/RenkuOS/Source/pull/1433) | registrar: don't hang on shutdown after an app_server restart | headless boot follow-up; desktop shutdown hang after an app_server restart; depends on #1362 |
| bfs-aborted-remove | [1572](https://github.com/RenkuOS/Source/pull/1572) | bfs: undo a failed deletion in the VFS, too | laptop assertion 2026-12-17; one mv panics main without any I/O error |
| block-cache-failed-read | [1592](https://github.com/RenkuOS/Source/pull/1592) | block_cache: finish a block's read when it fails, too | image cut while in use: unmount hung in block_cache_delete(); waiters, blkdebug bad sector |
| page-writer-unwritable-rest | [1593](https://github.com/RenkuOS/Source/pull/1593) | kernel/vm: page writer rests when it can write nothing | stress-ng revio hangs /boot within 30 s; air/OS 8e4cf38eac part 1 |
| vnode-free-discard | [1657](https://github.com/RenkuOS/Source/pull/1657) | vfs: free a removed node's pages before the file system removes it | soak (revio/filerace/hdd + copies) hangs /boot: the undertaker waits for a journal held in WaitIfOverQuota(); both archs |
| bfs-journal-replay-races | [1563](https://github.com/RenkuOS/Source/pull/1563) | bfs: fix journal races that can make replay skip or misread a log entry | debug build on x86_64: 7 hits before, 0 after (13 runs each) |
| bfs-log-flush-before-start | [1717](https://github.com/RenkuOS/Source/pull/1717) | bfs: flush the drive cache before moving the log start | resets and soak on x86_64 and x86 gcc2, flush cost on real hardware (about 10 % on deletes) |
| bfs-no-early-block-reuse | [1718](https://github.com/RenkuOS/Source/pull/1718) | bfs: make fsync() durable, and don't reuse freed blocks too early | after 12 hard resets 0 unreadable names (main: 941-1910), 0 files with foreign data (main: up to 377 of 500); depends on #1495, #1563, #1717 |
| bfs-create-entry-cache | [1737](https://github.com/RenkuOS/Source/pull/1737) | bfs: don't cache the ID of a file that wasn't created | racing creates: open() B_ERROR 138-209 per round -> 0-7, bad inode ids -> 0, x86_64 + x86 gcc2, soak clean |
| vfs-entry-cache-stale-hit | [1738](https://github.com/RenkuOS/Source/pull/1738) | vfs: ask the file system when a cached entry's node is gone | open() vs unlink: EBUSY 89-132 and B_BAD_DATA 3-11 per round -> 0, x86_64 + x86 gcc2, soak clean |
| bfs-no-trim-during-check | [1532](https://github.com/RenkuOS/Source/pull/1532) | bfs: don't wait for the journal in bfs_put_vnode() during a check | stock missed an inode in 9 of 10 checks on VM 109, fixed 0 of 10 |
| libnetservices2-redirect-credentials | [1491](https://github.com/RenkuOS/Source/pull/1491) | libnetservices2: drop credentials on a redirect to another origin | services-kit audit S13; on main after #1305 |
| signal-actions-signal-lock | [1366](https://github.com/RenkuOS/Source/pull/1366) | kernel/signal: protect signal actions with signal_lock | perf audit F23; pthread_kill 2 threads 95k -> 1.55M; #1275 merged, rebased 2026-12-15 |
| vfs-fd-free-hint | [1403](https://github.com/RenkuOS/Source/pull/1403) | vfs: start the search for a free descriptor at the first free slot | perf audit F9; open/close with 8000 fds open 190k -> 831k (x86_64), 179k -> 754k (32-bit) |
| libroot-user-mutex-release | [1464](https://github.com/RenkuOS/Source/pull/1464) | user mutexes: unlocking releases the mutex, lockers spin briefly (port of air/OS bffd3e0) | perf-audit F27 2026-12-14 |
| libroot-user-mutex-contention-test | [1477](https://github.com/RenkuOS/Source/pull/1477) | libroot: test contended user mutexes (split from #1464, stacked on it) | perf-audit F27 2026-12-14 |
| libroot-rwlock-reader-fast-path | [1465](https://github.com/RenkuOS/Source/pull/1465) | libroot: let rw_lock readers in without taking the mutex (after #1464) | perf-audit F27 2026-12-14 |
| bfs-file-map-unaligned | [1492](https://github.com/RenkuOS/Source/pull/1492) | bfs: don't map a file beyond its last block | BFS fuzzing 2026-12-15 |
| bfs-double-indirect-port | [1493](https://github.com/RenkuOS/Source/pull/1493) | bfs: keep the blocks of files in the double indirect range | BFS fuzzing 2026-12-15 |
| bfs-free-cookie-deleted | [1494](https://github.com/RenkuOS/Source/pull/1494) | bfs: do not index an inode removed while it was being closed | BFS fuzzing 2026-12-15 |
| bfs-abort-used-blocks | [1495](https://github.com/RenkuOS/Source/pull/1495) | bfs: restore the used block count and the groups on abort | BFS fuzzing 2026-12-15; updated 2026-12-18 with the group info (fuzz/bfs/abort-group-counters) |
| bfs-superblock-check | [1496](https://github.com/RenkuOS/Source/pull/1496) | bfs: check the super block before using its values | BFS fuzzing 2026-12-15 |
| bfs-block-range | [1498](https://github.com/RenkuOS/Source/pull/1498) | bfs: do not ask the block cache for blocks that are not on the volume | BFS fuzzing 2026-12-15 |
| bfs-allocated-size | [1499](https://github.com/RenkuOS/Source/pull/1499) | bfs: check an inode's data stream sizes when reading the inode | BFS fuzzing 2026-12-15 |
| bfs-inode-small-data | [1500](https://github.com/RenkuOS/Source/pull/1500) | bfs: check an inode's small data items when reading the inode | BFS fuzzing 2026-12-15 |
| bfs-inode-self-run | [1501](https://github.com/RenkuOS/Source/pull/1501) | bfs: an inode's block_run must name the block it is read from | BFS fuzzing 2026-12-15 |
| bfs-inode-alloc-in-use | [1502](https://github.com/RenkuOS/Source/pull/1502) | bfs: don't give a new inode the ID of a vnode in use | BFS fuzzing 2026-12-15 |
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
| sched-latency-core-index | [1296](https://github.com/RenkuOS/Source/pull/1296) | scheduler: don't pick a negative core in the latency estimate | see STATUS |
| sched-mode-root-check | [1297](https://github.com/RenkuOS/Source/pull/1297) | scheduler: only root may change the scheduler mode | see STATUS |
| scsi-lun-nonzero | [1613](https://github.com/RenkuOS/Source/pull/1613) | scsi: find and use devices at LUNs other than 0 | virtio-scsi disks not found, TODO 2026-12-14 |
| bfs-index-stale-entry | [1614](https://github.com/RenkuOS/Source/pull/1614) | bfs: remove a stale size or last_modified index entry by its value | crash with a growing file open: size query finds a wrong or unrelated file |
| fat-sync-deadlock | [1615](https://github.com/RenkuOS/Source/pull/1615) | fat: sync file data without holding the FAT or the vcache lock | sync during writes hangs a FAT volume for good |
| bfs-read-growing-write | [1658](https://github.com/RenkuOS/Source/pull/1658) | bfs: don't let reads see a file's new blocks before they are filled | BFS fuzzing: read() returned deleted data during a growing write; ftruncate growth lost writes |
| vfs-image-io | [1666](https://github.com/RenkuOS/Source/pull/1666) | kernel/fs: fix stack overflow and deadlock with volumes in image files | BFS fuzzing: double fault on fsync of a fragmented file in an image; scsi notifier deadlock in bfs_io (both archs) |
| nvme-lost-completion | [1678](https://github.com/RenkuOS/Source/pull/1678) | nvme_disk: keep ASPM off on the SK hynix PC300, and read a register before giving up on an interrupt | laptop NVMe stalls/hangs (USB/disk hang work): lost completions with ASPM L1 on |
| vfs-fd-position-lock | [1679](https://github.com/RenkuOS/Source/pull/1679) | kernel/fs: give each write through a shared descriptor its own position | shared-fd fuzzing: forked writers / threads on one descriptor lost about 5 of 6 lines |
| bfs-append-atomic | [1680](https://github.com/RenkuOS/Source/pull/1680) | bfs: don't let two O_APPEND writes land at the same end of the file | shared-fd fuzzing: writers with their own O_APPEND descriptors lost about 5 of 6 lines |
| bfs-attr-read-gap | [1681](https://github.com/RenkuOS/Source/pull/1681) | bfs: let attribute reads wait for a write that grows the attribute | BFS fuzzing: reads of a growing attribute returned old or deleted data (stacked on #1658) |
| bfs-small-data-rename | [1710](https://github.com/RenkuOS/Source/pull/1710) | bfs: move several attributes out of the inode when one is not enough | BFS fuzzing: renaming a file with many small attributes to a long name failed ("General system error") |
| file-cache-short-read | [1711](https://github.com/RenkuOS/Source/pull/1711) | file_cache: don't return old memory when a file is shortened during a read | read() returned old physical memory when another team shortened the file during the read |
| bfs-index-key-length | [1732](https://github.com/RenkuOS/Source/pull/1732) | bfs: let attributes that are too short for their index be removed | the key-length check asked for on #994; also short attributes in the inode couldn't be removed ("Invalid Argument") since #715 |
| bfs-check-report-entry | [1682](https://github.com/RenkuOS/Source/pull/1682) | bfs: report a directory entry that can't be opened under its own name | hard-reset testing: checkfs named unreadable entries after the next file, or not at all |
