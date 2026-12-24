# Submitted, not merged

Folders here have an open pull request on RenkuOS/Source (or a Gerrit
change). When it is merged, move the folder to `../merged/` and add its
row there; if it is closed without merging, move it to `../abandoned/`.
Not yet submitted: repo root. On hold: `../hold/`.

| Folder | RenkuOS PR | Subject | Notes |
|---|---|---|---|
| bfs-no-early-block-reuse | [1718](https://github.com/RenkuOS/Source/pull/1718) | bfs: make fsync() durable, and don't reuse freed blocks too early | after 12 hard resets 0 unreadable names (main: 941-1910), 0 files with foreign data (main: up to 377 of 500); depends on #1495, #1563, #1717 |
| bfs-append-atomic | [1680](https://github.com/RenkuOS/Source/pull/1680) | bfs: don't let two O_APPEND writes land at the same end of the file | shared-fd fuzzing: writers with their own O_APPEND descriptors lost about 5 of 6 lines |
| virtio-scsi-one-request | [1817](https://github.com/RenkuOS/Source/pull/1817) | virtio_scsi: take one request at a time | many-disks phase 2: two disks on one virtio-scsi controller hang under load (bus overflow never cleared); x86_64 + x86 gcc2, speed unchanged |
| net-no-duplicate-address | [1808](https://github.com/RenkuOS/Source/pull/1808) | network/stack: refuse a second copy of an interface address | the same address could be added to an interface many times; removing one copy broke ARP for it (packetdrill remote mode); x86_64 + x86 gcc2 + laptop |
| intel-panel-real-refresh | [1945](https://github.com/RenkuOS/Source/pull/1945) | intel_extreme: report the refresh rate a scaling panel really runs at | user request 2026-12-23, stacked on #1930 |
| ext2-short-growing-write | [1968](https://github.com/RenkuOS/Source/pull/1968) | ext2: don't keep the new size of a growing write that fell short | sibling of #1852: a short or failed growing write kept the full size, the tail showed deleted data; tested on main + #905 (which fixes the ENOSPC panic the test hits); x86_64 VBox, x86 gcc2, laptop |
| bfs-journal-ioerror | [1962](https://github.com/RenkuOS/Source/pull/1962) | bfs: fail fsync() and short log writes after a journal failure (follow-up to #1855) | after #1855 a failed journal still returned success from fsync(), a log write that stopped partway counted as written (stale blocks replayed), and "no space in log after sync" still panicked; stacked on #1855 + #1718 |
