## Summary

Closing a descriptor that was disconnected while `poll()` or `select()` waited on it panics the kernel:

```
PANIC: vm_page_fault: unhandled page fault in kernel space at 0x50
deselect_select_infos() <- close_fd_index() <- _user_close()
```

A descriptor is disconnected when its volume is unmounted by force (`unmount -f`), or when a driver unpublishes its device with disconnect. After that, `deselect_fd()` could no longer get the descriptor, so `poll()` and `select()` returned without unlinking their select infos, and then freed them. A later `close()` walked those freed infos and called the deselect hook through `descriptor->ops`, which `put_fd()` had already set to NULL when it closed the disconnected descriptor.

`disconnect_fd()` now takes the slot's select infos and deselects them the way `close()` (`remove_fd()`) does, with the same context lock held. The waiting `poll()` or `select()` then wakes with `B_EVENT_INVALID` (`POLLNVAL`), as it would after a `close()`. To do that, `disconnect_fd()` needs the I/O context and the slot; its only caller, `disconnect_mount_or_vnode_fds()`, has both and already holds the context lock.

After review, this also covers a descriptor that is in several slots (after `dup()`, or in a child after `fork()`), and a `poll()` that is just starting:

- Each select info in a slot's list holds a reference to the descriptor, so `put_fd()` cannot close the object of a disconnected descriptor while any slot still has infos for it. The references are released with `put_fd()` when the infos leave the list (`deselect_fd()`, `remove_fd()`, `dup2()` eviction, `disconnect_fd()`), so the object is still closed early once they are gone.
- The disconnect loop also deselects slots whose descriptor has already been disconnected through another slot or team.
- `deselect_fd()` removes the info from the slot of a disconnected descriptor too. Otherwise a `poll()` in another team that shares the descriptor and times out before the loop reaches its slot would free an info that is still listed.
- `select_fd()` drops the context lock while it calls the select hooks. After re-locking it now also refuses a descriptor that has been disconnected meanwhile, as it does one that has been closed.

Any program that polls a file, FIFO or device on a volume that gets force-unmounted can panic the kernel this way; it does not need packetdrill or the tunnel driver (found while porting packetdrill). On FreeBSD a forced unmount or `revoke(2)` moves the vnode to deadfs (`vgone()`), so later `poll()` and `close()` calls reach deadfs operations, never the old file system's hooks. POSIX `poll()` reports `POLLNVAL` for a descriptor that is no longer valid, which is what a waiting `poll()` now gets.

Haiku master, R5OS and air/OS have the same code; no other open or merged RenkuOS PR changes it.

**Depends on #1558.** This branch is stacked on #1558 (`kernel/fs: close disconnected descriptors only once`, head 9670f75f3e): its reference counting in `put_fd()`, `close_fd()` and `select_fd()` is what makes the per-info references safe. Until #1558 merges, the diff here shows both commits; this PR's own change is the top commit only.

## Revert plan

Revert the top commit (vfs: deselect a descriptor when it is disconnected). It touches only `fd.h`, `fd.cpp` (`disconnect_fd()`, `deselect_select_infos()`, `select_fd()`, `deselect_fd()`) and the disconnect loop in `vfs.cpp`; #1558 stays as it is and does not depend on it.

## How this was tested

Builds: stock nightly hrev60072+3365 (x86_64, built 2026-12-19) and hrev60072+3092 (x86_gcc2h, built 2026-12-17), each with a test kernel from the same source plus #1558 and this change, installed as a repackaged `haiku` package; the md5 of the running kernel file was checked after every reboot. On 3092, #1558 needed one context-only conflict resolved (two `ASSERT`s in `close_fd()` that 3092 does not have yet); this commit applies unchanged.

Test program: it opens a FIFO (or a regular file) on a fresh 64 MB BFS image and polls it; the volume is then force-unmounted, and the program closes its descriptors. Cases, with 4 threads where it loops:

- plain: one descriptor, one `poll()`
- dup: `b = dup(a)`, `poll(b)`, `close(b)`, `close(a)` (the review's example)
- fork: the child polls the inherited descriptor, the parent polls a `dup()` of it
- loop: threads call `poll()` with a 1 ms timeout in a tight loop through the unmount (FIFO and regular file)
- forkloop: the same in a forked child and in the parent at once (FIFO and regular file)

Each run is checked for: every poller woken with `POLLNVAL`, every `close()` returns 0, every process ends, `checkfs` on the remounted image.

- Previous revision of this PR (2b559f8617, without #1558), x86_64 VM: plain passes, dup panics at 0x50 in `deselect_select_infos()` <- `close_fd_index()` on `close(b)`, as the review predicted.
- This revision, QEMU/Proxmox VM, x86_64: 10 cycles of all 7 cases: every poller woke with `POLLNVAL`, every `close()` returned 0, `checkfs` exit 0, no panic.
- This revision, QEMU/Proxmox VM, x86_gcc2h: the same 10 cycles of all 7 cases: 70 runs, 0 bad, `checkfs` exit 0, no panic.
- This revision, real hardware, Dell XPS 15 9560 (x86_64, NVMe): 10 cycles of all 7 cases: 70 runs, 0 bad, `checkfs` exit 0, no panic.
- Every `poll()` and `select()` now goes through the changed reference handling, so ordinary polling was rerun on this revision: stress-ng 0.21.04 `--poll 2 --fifo 2 --pipe 2 --dup 2 --udp 2 --sock 2 -t 60`, twice on each of x86_64 and x86_gcc2h (VM): every run passed 12, failed 0. Speed, on the real hardware above, rounds alternating stock and this revision (stock, patched, stock, patched): `stress-ng --poll 2 -t 30` did 4.68 to 4.74 million bogo ops on stock and 4.80 to 4.82 million with this change, and free memory after the four rounds stayed within 14 MB of each other (lowest after a stock round), so no slowdown or leak shows.
- The device path (a test-only tunnel driver build that unpublishes with disconnect) was tested on the previous revision only (x86_64: pollers got `POLLNVAL`, where it panicked before); `disconnect_fd()` is reached the same way from both paths.

## Known limits

Only descriptors disconnected through `disconnect_mount_or_vnode_fds()` (forced unmount, device unpublish with disconnect) change. `fs_shell` has its own `disconnect_fd()` without select support and is untouched.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
