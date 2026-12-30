Draft. Still to do: tests with the fix on x86_64, x86_gcc2h and real hardware.

## What

Writing a large new attribute on BFS can crash the kernel when memory is short: `PANIC: rw_lock_read_unlock(): lock ... not read-locked`. This lets the inode go while its data is written, so it can't happen anymore.

It happens on hrev60072+4281 too. Growing one attribute to 4000 MiB on a VM with 4 GiB of memory is enough.

## Why

A new attribute's inode stays write locked by the transaction that creates it. `Inode::WriteAt()` released only its own lock before it wrote the data, so the data was written with the inode still locked by the same thread.

When memory is short, the file cache lets that thread write modified pages back itself. `bfs_io()` then takes the inode's read lock, which only nests in the write lock the thread already holds. The disk driver's thread finishes the request and unlocks a read lock that doesn't exist, and the kernel panics.

`WriteAt()` now gives up the transaction's lock while the data is written, and takes it again before it changes the inode. `write_stat()` already does the same when it zeroes the new part of a file. The transaction itself keeps other threads from changing the inode meanwhile. New long symbolic links take the same path. The data of regular files is not affected: it is written outside of a transaction.

air/OS found the same panic and fixed it differently ([aaa0b23f2d25](https://github.com/airos-works/haiku/commit/aaa0b23f2d2512c913eae08aa72abbf1d7c0453b)): there, `bfs_io()` doesn't use asynchronous I/O in this case. Haiku's `WriteAt()` also writes the data with the transaction's lock held, so it should have the same bug; I read that code but didn't test it.

## Revert plan

Revert the commit. It changes no on-disk format, setting or public API, so there is nothing to clean up. After a revert, the panic can come back.

## How this was tested

The panic was seen on x86_64 with hrev60072+4281, and on x86_64 and x86_gcc2h with #2434, always with a 4000 MiB attribute.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
