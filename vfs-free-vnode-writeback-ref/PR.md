# vfs: lend a vnode a reference while free_vnode() writes it back

`free_vnode()` calls the file system's `fsync()` for a vnode whose reference count is already 0. BFS (and FAT and exFAT) take a reference with `acquire_vnode()` for each I/O request they start, and `acquire_vnode()` panics on a node without references: `acquire_vnode(...): node wasn't used!` in the vnode undertaker.

Usually there is nothing to write by then, because `free_unused_vnodes()` writes an unused vnode back while it still holds a reference. But a vnode released while its volume is being force-unmounted is freed right away, with whatever pages its last user dirtied, and so are the vnodes `fs_unmount()` frees itself. `unmount -f` on a volume being written to panicked every time.

Now `free_vnode()` sets the count to 1 for the `fsync()` and afterwards waits for the I/O requests to drop their references. It sets the count with `sVnodeLock` write locked: `get_vnode()` increments a count above 0 without the vnode lock, but only with `sVnodeLock` read locked and after seeing the node not busy, so no lookup that saw the node before it became busy can add a reference on top of the loan.

What I am unsure about: the wait after the `fsync()` is a `snooze(1000)` loop. Only the file system's own I/O references can be outstanding there and they go away as the requests finish, but say so if you would rather have a condition variable.

## Found by / Standard / Other systems

- Found by: a VFS stress test written for a scaling patch (#1311): 8 threads doing stat/open/create/write/rename/unlink on a scratch BFS volume while `unmount -f` runs under them. The stock kernel panicked in the first cycle.
- Standard: none (forced unmount is not in POSIX).
- FreeBSD keeps a hold count (`v_holdcnt`) apart from the use count, so a vnode being written back on its last release stays held while its use count is 0. Linux writes an inode back in `iput_final()` with `I_WILL_FREE` set, before evicting it. Haiku has the same code as RenkuOS.

## Revert plan

Revert 179778f487 (one file, `src/system/kernel/fs/vfs.cpp`). Nothing depends on it; a revert brings back the panic on forced unmount under load and changes nothing else.

## How this was tested

Stress on a 4 GB scratch disk formatted BFS: 8 walker threads (stat, open, create, write, rename, unlink, mkdir, readdir on a 64x16 tree) for 20 s per cycle; at 12 s `unmount -f` under them; `checkfs` every 5th cycle.

| Machine | main | with this change |
|---|---|---|
| x86_64 VM, 2 vCPUs (base 2027-1, only the kernel replaced) | panic in cycle 1 (`acquire_vnode(): node wasn't used!`) | 40 cycles, 0 unexpected errors, `checkfs` clean |
| x86 gcc2 VM, 2 vCPUs, 32-bit | (stock panics the same way) | 40 cycles, 0 unexpected errors, `checkfs` clean |

On both, with the change: 10 cycles of plain (non-forced) unmounts, and a 20-minute 16-thread soak (53.7 and 52.7 million operations) with a clean unmount and `checkfs` at the end: no unexpected error, no panic. Built without warnings for x86_64 and x86 gcc2.

## Known limits

- Other file systems with an I/O hook that does not take references are unaffected either way.

Assisted-by: Claude Opus 5.5
