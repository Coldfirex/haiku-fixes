# kernel: poll() and select() no longer write-lock the descriptor table (airos-works/haiku#227)

poll() and select() call select_fd() for every descriptor on entry and deselect_fd() for every descriptor on exit. Both took the team's descriptor table lock (io_context::lock) as a write lock, only to add or remove a select_info on that descriptor's list. Every read(), write(), recv() and other descriptor call of the same team read-locks that table in get_fd(). So a thread that polls many descriptors in a loop makes all other threads of its team queue behind each of those write locks, and two polling threads queue behind each other.

With this change, select_fd() and deselect_fd() only read-lock the table. The lists get a spinlock of their own, select_infos_lock, which orders the polling threads among themselves. The read lock is enough to keep the lists and the table in place: remove_fd(), dup2_fd() and vfs_resize_fd_table(), which take a list away or replace the array, still write-lock the table, so they never run beside a select_fd() or deselect_fd(), and they do not need the spinlock. Nothing blocks while the spinlock is held: it covers two pointer stores, or a walk of one descriptor's list.

This is air/OS ca687070e8 by jmgasper, ported as is, with jmgasper as the author. The io_context hunk is placed by hand, because RenkuOS has first_free_fd in that struct. Haiku has the same write lock.

io_context is in the private kernel header vfs.h, and no add-on uses it, so the new field only changes the kernel.

## Found by / Standard / Other systems

Found while looking for kernel scaling bottlenecks, then measured with a small test (polcontend: N threads pread() one byte from /dev/zero in a loop, while one thread polls 64 idle pipes with timeout 0). No standard applies: POSIX says nothing about how poll() and read() share locks. Linux and FreeBSD do not take a table-wide write lock in poll(): Linux looks up each descriptor under RCU and queues on the file's own wait queue, and FreeBSD looks up descriptors without a lock (fget_unlocked) and keeps select records per thread. air/OS fixed it on 2026-11-27 with this change.

Related: #1801 (mine) changes deselect handling for disconnected descriptors in the same two functions. The changes work together; whichever merges second needs a small rebase.

## Revert plan

One commit, three files (headers/private/kernel/vfs.h, src/system/kernel/fs/fd.cpp, src/system/kernel/fs/vfs.cpp): `git revert` it. The struct field goes back with it, and since io_context is private to the kernel, nothing else needs rebuilding. No on-disk format change, no public ABI change, and no merged change depends on it.

## How this was tested

All A/B runs are on the nightly build hrev60072+3596 (source 4e920a21cf), with the change applied on top of that source as 2ee7d4abea (the same diff as this branch). Base and fix kernels were built in the same tree, with 0 warnings. For each run, a copy of the stock haiku package with only the kernel replaced was installed, and the running kernel was checked by md5 after the reboot.

**polcontend** (5 s runs, mean of 3; reads/s of the readers and poll()/select() calls/s of the polling thread):

| machine | test | stock reads/s | fix reads/s | stock calls/s | fix calls/s |
|---|---|---|---|---|---|
| x86_64 VM, 2 CPUs | 4 readers, no polling (control) | 7.78 M | 7.69 M | - | - |
| | 4 readers + poll | 5.07 M | 7.44 M | 74 | 1474 |
| | 4 readers + select | 4.21 M | 8.06 M | 59 | 1474 |
| x86_gcc2 VM, 2 CPUs | 4 readers, control | 6.40 M | 6.34 M | - | - |
| | 4 readers + poll | 4.18 M | 6.00 M | 71 | 1396 |
| | 4 readers + select | 3.49 M | 6.15 M | 59 | 1308 |
| Dell XPS 15 9560 (i7-7700HQ, 8 threads), x86_64 | 8 readers, control | 10.34 M | 10.43 M | - | - |
| | 8 readers + poll | 1.11 M | 9.74 M | 579 | 7106 |
| | 8 readers + select | 1.23 M | 9.42 M | 372 | 4751 |

With one thread polling, the readers on the laptop got about a tenth of their normal rate on stock, and nearly all of it with this change. The poller itself makes 12 to 20 times more calls. Without a poller, both kernels are the same within noise.

**Stress, both architectures.** stress-ng 0.21.04 with `--verify`: poll, pipe, fifo, dup, fd-fork, sock, sockpair and pipeherd (VMs, 4 instances x 60 s) and poll, pipe, fifo, dup and sock (laptop, 8 x 45 s) passed on stock and with this change, with the same bogo ops within noise. fd-race and eventfd are not implemented on Haiku. close crashes in stress-ng itself on both kernels (a 256 KiB array on a thread stack), so it was left out.

**Soak.** 30 minutes of stress-ng poll 2, pipe 2, sock 1, dup 2, fd-fork 1 and pipeherd 1 with `--verify`, with polcontend poll and select loops running alongside:
- x86_64 VM (2 CPUs), also with sockpair 1: 10 of 10 passed, no polcontend failure, no panic or assert.
- x86_gcc2 VM (2 CPUs), without sockpair (see below): 9 of 9 passed over the full 30 minutes, no polcontend failure, no panic or assert.

On the x86_gcc2 VM, a first soak that included sockpair stopped after 3 minutes on sockpair "read error detected". That is a false alarm in stress-ng, not this change, and the stock kernel shows it too. The stressor checksums each read() of a stream socket as if it were exactly one 4096-byte write, but stream sockets keep no write boundaries, so one short read makes every later read on that socket fail. A copy of its loop that also checks every byte of the stream found 624,573 such failures on the stock kernel, with 0 bytes wrong. The 32-bit soak was rerun without sockpair.

No panic or assert in any syslog. All machines were back on stock after the tests.

## Known limits

- Two threads polling the same descriptor still take turns on the spinlock while they add or remove their entries. That is a few instructions each, not a whole call.
- deselect_fd() still read-locks the table for each descriptor; that lock is shared with every other reader, so it no longer queues them.

Ported-from: airos-works/haiku ca687070e85435ea13c65451117ada993b98bd10
Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
