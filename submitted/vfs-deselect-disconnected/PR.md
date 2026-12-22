## Summary

Closing a descriptor that was disconnected while `poll()` or `select()` waited on it panics the kernel:

```
PANIC: vm_page_fault: unhandled page fault in kernel space at 0x50
deselect_select_infos() <- close_fd_index() <- _user_close()
```

A descriptor is disconnected when its volume is unmounted by force (`unmount -f`), or when a driver unpublishes its device with disconnect. After that, `deselect_fd()` can no longer get the descriptor, so `poll()` and `select()` returned without unlinking their select infos, and then freed them. A later `close()` walked those freed infos and called the deselect hook through `descriptor->ops`, which `put_fd()` had already set to NULL when it closed the disconnected descriptor.

`disconnect_fd()` now takes the slot's select infos and deselects them the way `close()` (`remove_fd()`) does, while the descriptor is still connected and with the same context lock held. The waiting `poll()` or `select()` then wakes with `B_EVENT_INVALID` (`POLLNVAL`), as it would after a `close()`. To do that, `disconnect_fd()` needs the I/O context and the slot; its only caller, `disconnect_mount_or_vnode_fds()`, has both and already holds the context lock.

Any program that polls a file, FIFO or device on a volume that gets force-unmounted can panic the kernel this way; it does not need packetdrill or the tunnel driver (found while porting packetdrill). On FreeBSD a forced unmount or `revoke(2)` moves the vnode to deadfs (`vgone()`), so later `poll()` and `close()` calls reach deadfs operations, never the old file system's hooks. POSIX `poll()` reports `POLLNVAL` for a descriptor that is no longer valid, which is what a waiting `poll()` now gets.

Haiku master (including 6ef16c3bf6, which fixes `put_fd()` races only), R5OS and air/OS have the same code; no open or merged RenkuOS PR changes it. This conflicts textually with my open #1558 in two places (`fd.h` prototypes, the body of `disconnect_fd()`); the changes combine directly (deselect first, then set `O_DISCONNECTED` with `atomic_or()`), and whichever of the two merges second will be rebased and retested.

## Revert plan

Revert commit 2b559f86176803e33667db30118893913fa0c4a1. It touches only `disconnect_fd()` (`fd.cpp`, prototype in `fd.h`) and its one caller in `vfs.cpp`; nothing else depends on the new parameters.

## How this was tested

Builds: stock nightly hrev60072+3365 (x86_64, built 2026-12-19) and hrev60072+3092 (x86_gcc2h, built 2026-12-17), each with a test kernel from the same source plus this patch, installed as a repackaged `haiku` package; the md5 of the running kernel file was checked after every reboot. The patch applies to current main unchanged (main has not touched these three files since).

The test program opens a FIFO on a fresh BFS scratch volume and polls it; the volume is then force-unmounted, and the program reads and closes the descriptor.

- QEMU/Proxmox VM, x86_64, stock kernel: PANIC at 0x50 in `deselect_select_infos()` on `close()`, without the tunnel driver or packetdrill.
- Same VM, patched kernel: `poll()` wakes after the unmount with revents 0x1000 (`POLLNVAL`), `read()` fails with `EBADF`, `close()` returns 0, no panic.
- Stress: 30 forced-unmount cycles under three FIFO pollers, one holder and one plain-file poller, with a random delay before each unmount: 0 failures, every process ended. Run on x86_64, x86_gcc2h and real hardware.
- Real hardware: Dell XPS 15 9560 (x86_64, NVMe boot disk), scratch volume on a Seagate Backup Plus Slim 2 TB USB disk: same `POLLNVAL` result, stress 0 failures, `checkfs` on the remounted volume exit 0 (0 blocks not allocated / already set / could be freed).
- The other caller path (device unpublished with disconnect): a test-only tunnel driver build that unpublishes with disconnect, on x86_64: pollers get `POLLNVAL`; this exact case panicked before.
- stress-ng 0.21.04 `--poll --fifo --pipe --dup` (x86_64) and `--poll --fifo --pipe --dup --udp --sock` (x86_gcc2h), 2 instances each, 60 s: all passed, 0 failed.

## Known limits

Only descriptors disconnected through `disconnect_mount_or_vnode_fds()` (forced unmount, device unpublish with disconnect) change. `fs_shell` has its own `disconnect_fd()` without select support and is untouched.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
