# Submitted, not merged

Folders here have an open pull request on RenkuOS/Source (or a Gerrit
change). When it is merged, move the folder to `../merged/` and add its
row there; if it is closed without merging, move it to `../abandoned/`.
Not yet submitted: repo root. On hold: `../hold/`.

| Folder | RenkuOS PR | Subject | Notes |
|---|---|---|---|
| http-auth-same-origin | [1459](https://github.com/RenkuOS/Source/pull/1459) | libnetservices: keep request credentials to the URL's origin | services kit audit S3; was held until #1293 merged |
| bfs-no-early-block-reuse | [1718](https://github.com/RenkuOS/Source/pull/1718) | bfs: make fsync() durable, and don't reuse freed blocks too early | after 12 hard resets 0 unreadable names (main: 941-1910), 0 files with foreign data (main: up to 377 of 500); depends on #1495, #1563, #1717 |
| bfs-create-entry-cache | [1737](https://github.com/RenkuOS/Source/pull/1737) | bfs: don't cache the ID of a file that wasn't created | racing creates: open() B_ERROR 138-209 per round -> 0-7, bad inode ids -> 0, x86_64 + x86 gcc2, soak clean |
| file-cache-disable-endless-flush | [1779](https://github.com/RenkuOS/Source/pull/1779) | kernel/vm: report that modified pages could not be written | stacked on #1774: fsync()/msync() report failed write-back (were 0), open(O_NOCACHE) of an unwritable file fails at once instead of looping forever; tested x86_64 + 32-bit VMs, laptop (on main alone), 3 x86_64 truncate soaks |
| bfs-open-trunc-gaplock | [1788](https://github.com/RenkuOS/Source/pull/1788) | bfs: let open(O_TRUNC) wait for the writes in progress | stacked on #1658: pwrite() no longer returns short when another thread opens the file with O_TRUNC; 32-bit, x86_64 and laptop: ~1400-2700 short writes per run -> 0 |
| bfs-abort-used-blocks | [1495](https://github.com/RenkuOS/Source/pull/1495) | bfs: restore the used block count and the groups on abort | BFS fuzzing 2026-12-15; updated 2026-12-18 with the group info (fuzz/bfs/abort-group-counters) |
| bfs-superblock-check | [1496](https://github.com/RenkuOS/Source/pull/1496) | bfs: check the super block before using its values | BFS fuzzing 2026-12-15 |
| bfs-btree-walk-bound | [1504](https://github.com/RenkuOS/Source/pull/1504) | bfs: stop B+tree walks that run in a cycle | BFS fuzzing 2026-12-15 |
| bfs-visitor-dir-cycle | [1512](https://github.com/RenkuOS/Source/pull/1512) | bfs: do not walk a directory twice in FileSystemVisitor | BFS fuzzing 2026-12-15 |
| vfs-image-io | [1666](https://github.com/RenkuOS/Source/pull/1666) | kernel/fs: fix stack overflow and deadlock with volumes in image files | BFS fuzzing: double fault on fsync of a fragmented file in an image; scsi notifier deadlock in bfs_io (both archs) |
| bfs-append-atomic | [1680](https://github.com/RenkuOS/Source/pull/1680) | bfs: don't let two O_APPEND writes land at the same end of the file | shared-fd fuzzing: writers with their own O_APPEND descriptors lost about 5 of 6 lines |
| virtio-scsi-one-request | [1817](https://github.com/RenkuOS/Source/pull/1817) | virtio_scsi: take one request at a time | many-disks phase 2: two disks on one virtio-scsi controller hang under load (bus overflow never cleared); x86_64 + x86 gcc2, speed unchanged |
| bfs-short-growing-write | [1852](https://github.com/RenkuOS/Source/pull/1852) | bfs: don't keep the new size of a growing write that fell short | Akakor's report on #1658 + perf-scaling's fatwr: a short growing write kept the full size and showed old disk data; stacked on #1495 |
| tunnel-delete-while-open | [1792](https://github.com/RenkuOS/Source/pull/1792) | tunnel: survive deleting an interface whose device file is open | found with packetdrill: closing/opening /dev/tun/N after the interface is deleted panics (module unloaded); x86_64 + x86 gcc2, 300-cycle stress |
| net-consumer-before-queue | [1793](https://github.com/RenkuOS/Source/pull/1793) | network/stack: stop the consumer thread before freeing its queue | interface deleted under receive load panics (destroyed mutex); found with #1792's stress; x86_64 + x86 gcc2 |
| net-route-source-address | [1794](https://github.com/RenkuOS/Source/pull/1794) | network/stack: give a route the address on its gateway's subnet | routes got the first IPv4 address: source 0.0.0.0 with an unconfigured first address (packetdrill udp_client hang) or the wrong subnet; x86_64 + x86 gcc2 |
| libnetwork-getifaddrs-aliases | [1807](https://github.com/RenkuOS/Source/pull/1807) | libnetwork: list every address in getifaddrs() | getifaddrs() listed only the first address of each interface (packetdrill remote mode added its address again every run); x86_64 + x86 gcc2 |
| net-no-duplicate-address | [1808](https://github.com/RenkuOS/Source/pull/1808) | network/stack: refuse a second copy of an interface address | the same address could be added to an interface many times; removing one copy broke ARP for it (packetdrill remote mode); x86_64 + x86 gcc2 + laptop |
| intel-scaled-modes | [1930](https://github.com/RenkuOS/Source/pull/1930) | intel_extreme: list the scaled high-DPI modes when the VBT panel size is a placeholder | user request: #703 modes missing on the XPS 15 9560 (placeholder VBT panel size) |
| block-cache-unused-write-assert | [1933](https://github.com/RenkuOS/Source/pull/1933) | block_cache: do not drop the lock to reuse or free an unused block |
