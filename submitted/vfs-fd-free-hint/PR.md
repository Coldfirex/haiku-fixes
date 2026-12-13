# vfs: start the search for a free descriptor at the first free slot

`insert_fd()`, behind `open()`, `socket()`, `dup()`, `fcntl(F_DUPFD)` and every other call that creates a descriptor, looked for the lowest free slot from slot 0 every time, holding the I/O context's write lock. With many descriptors open, each new one cost a scan over all of them, and the scan blocked every other thread of the team that opens, closes or looks up a descriptor.

The I/O context now remembers the slot below which all slots are in use (`first_free_fd`). `insert_fd()` starts there unless it is asked for a higher slot, and moves it to the slot it finds. Closing a descriptor, in `remove_fd()` and in `vfs_exec_io_context()` for close-on-exec ones, moves it back down. The hint is only ever lower than or equal to the first free slot, so the lowest free descriptor is still returned, as POSIX requires. A new context starts at 0 (it is zeroed), which is always safe, also for a forked child whose close-on-fork descriptors left holes. `dup2()` only fills a slot, which never invalidates the hint. Shrinking the table is refused while slots beyond the new size are in use, so the hint never points past the table either.

## Found by / Standard / Other systems

- Found by: a scaling audit; bench `fdscan` (open()+close() and socket()+close() per second while N descriptors are held). Stock slows down 4.3x at 8000 held descriptors.
- Standard: POSIX.1-2024, open() and dup(): "the lowest numbered unused file descriptor" (kept; checked by `fdorder` below).
- Other systems: Linux keeps the same hint (`files_struct.next_fd`, used by `alloc_fd()` with a bitmap search); FreeBSD keeps `fd_freefile` in `struct filedesc`. Haiku has the same linear scan as RenkuOS (`new_fd_etc()` in `src/system/kernel/fs/fd.cpp`).

## Revert plan

Revert d4631faa74 (`headers/private/kernel/vfs.h`, `src/system/kernel/fs/fd.cpp`, `src/system/kernel/fs/vfs.cpp`). Nothing depends on it; descriptor allocation goes back to scanning from slot 0. `io_context` is kernel-private; kernel modules only pass pointers to it.

## How this was tested

Two 2-vCPU VMs on the RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, i.e. Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 1), with the kernel built from main f3139561f5 with this change; each kernel measured right after its own boot.

`fdscan`, open()+close() per second with N descriptors held (soft limit raised to the hard limit, 8192):

| held | x86_64 stock -> patched | x86 gcc2 stock -> patched |
|---|---|---|
| 0 | 821k -> 794k | 751k -> 757k |
| 1000 | 588k -> 811k | 532k -> 754k |
| 4000 | 300k -> 834k | 293k -> 731k |
| 8000 | 190k -> 831k | 179k -> 754k |

socket()+close() at 8000 held: 104k -> 186k (x86_64), 116k -> 232k (x86). `stress-ng --dup 2 -t 20` (dups until the 256-slot default table is full): 274k -> 541k bogo ops/s on x86_64, 252k -> 457k on x86.

Correctness: `fdorder` keeps a model of the table and checks that every `open()`, `socket()`, `dup()` and `fcntl(F_DUPFD, n)` returns the lowest free descriptor (at or above n), through random closes and `dup2()` into random slots, then in a forked child, after `exec()` with close-on-exec descriptors, and after shrinking and growing `RLIMIT_NOFILE`: 100000 rounds OK on both kernels and both architectures.

Stress, both architectures: the VFS reference count stress (40 cycles of mount, 8 walker threads, unmount; checkfs every 5th), a 10-minute 16-thread walk on a scratch BFS volume (27.1M ops x86_64, 26.1M ops x86, 0 unexpected errors, clean unmount, checkfs clean), and `stress-ng --open 2 --dup 2 --sock 1 --fork 1 --exec 1 -t 120`: no failures, no panics.

Multi-threaded open/close of one team is unchanged: it is limited by the I/O context's write lock itself, not by the scan.

Assisted-by: Claude Opus 5.5
