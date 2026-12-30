## What

Writing an attribute on BFS can crash the kernel: `PANIC: rw_lock_read_unlock(): lock ... not read-locked`. This lets the inode go while its data is written, so it can't happen anymore.

Two calls are enough on hrev60072+4281, with plenty of free memory: `fs_write_attr()` of 100 bytes at position 0, and then of 8092 bytes at position 100. A large new attribute (4000 MiB on a VM with 4 GiB of memory) does it as well.

## Why

A new attribute's inode stays write locked by the transaction that creates it. `Inode::WriteAt()` released only its own lock before it wrote the data, so the data was written with the inode still locked by the same thread.

The write can need I/O of its own. When it changes only a part of a page, that page is read first, as in the example above: the second write moves the attribute out of the inode and into a new one. When memory is short, the file cache also lets the thread write modified pages back itself. Either way, `bfs_io()` takes the inode's read lock, which only nests in the write lock the thread already holds. The disk driver's thread finishes the request and unlocks a read lock that doesn't exist, and the kernel panics.

`WriteAt()` now gives up the transaction's lock while the data is written, and takes it again before it changes the inode. `write_stat()` already does the same when it zeroes the new part of a file. The transaction itself keeps other threads from changing the inode meanwhile. New long symbolic links take the same path. The data of regular files is not affected: it is written outside of a transaction.

air/OS found the same panic and fixed it differently ([aaa0b23f2d25](https://github.com/airos-works/haiku/commit/aaa0b23f2d2512c913eae08aa72abbf1d7c0453b)): there, `bfs_io()` doesn't use asynchronous I/O in this case. Haiku's `WriteAt()` also writes the data with the transaction's lock held, so it should have the same bug; I read that code but didn't test it.

## Revert plan

Revert the commit. It changes no on-disk format, setting or public API, so there is nothing to clean up. After a revert, the panic can come back.

## How this was tested

On hrev60072+4281, with only the bfs add-on replaced by one with this change. The checksums of the loaded kernel and add-on were compared before each run.

| | Without this change | With this change |
|---|---|---|
| x86_64 VM, attribute written in two parts, 8 KiB | panic | no panic |
| x86_64 VM, 4000 MiB attribute: written whole, and stopped by Ctrl-C, SIGTERM and `kill -9` | panic | no panic, `checkfs -c` clean |
| x86_64 VM, 6 programs writing attributes and reading them back, with normal memory and with 0 MB free | panic | no panic, no wrong data, `checkfs -c` clean |
| x86_64 VM, small volume filled with attributes 20 times | not run | no panic, `checkfs -c` clean, 8 files with wrong data (see below) |
| x86_gcc2h VM, attribute written in two parts, 8 KiB | panic | no panic |
| x86_gcc2h VM, 4000 MiB attribute, as above | panic | no panic, `checkfs -c` clean |
| x86_gcc2h VM, 6 programs, with normal memory and with 2 MB free | panic | no panic, no wrong data, `checkfs -c` clean |
| x86_gcc2h VM, small volume filled with attributes 20 times | not run | no panic, no wrong data, `checkfs -c` clean |
| Laptop with an NVMe drive, x86_64, 32 GiB of memory: all of the above, with normal memory and with 2 to 18 MB free | not run | no panic, no wrong data in the 6 programs and the small volume, `checkfs -c` clean |

"Clean" means no missing blocks and no blocks used twice. Both VMs had blocks before that no file owns, and their number didn't change on x86_gcc2h; on x86_64 it was the same after both runs with the change. On the laptop it didn't change either.

On the laptop, the WiFi driver also had the change from #2413: an earlier run there ended in the panic which that one fixes. One `checkfs -c` ran while almost no memory was free, and stopped with "Out of memory"; the ones after it, with normal memory, are clean. With so little memory, a signal took 16 to 135 seconds to end the 4000 MiB write; this change doesn't try to make that faster.

The [tests and their output](https://github.com/Coldfirex/haiku-fixes/tree/main/bfs-attr-write-lock/evidence) are in haiku-fixes.

## Another bug this uncovers

Without this change, the second write in the example panics. With it, the write succeeds, but the first 100 bytes of the attribute read as zeros: `WriteAttribute()` removes the small attribute from the inode without copying what it held. That is most likely what the 8 files with wrong data are: that run began with writes of 1 byte and up. On x86_gcc2h the first write was at least 4 KiB, which avoids this bug, and no file was wrong. In the same way, a small write into an existing larger attribute, 10 bytes at position 100 of 8192, leaves an attribute of only 10 bytes; that happens without this change, too. This change doesn't touch that code. Both get their own PR; air/OS has fixed them as well.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
