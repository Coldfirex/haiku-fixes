# vfs: fix the cleanup when publish_vnode() fails to create sub vnodes

## Problem
`pipe()` under memory exhaustion panics the kernel:

    PANIC: vm_page_fault: unhandled page fault in kernel space at 0x18
    publish_vnode() + 0x2a0 <- rootfs_create_special_node() + 0xc8 <- _user_create_pipe() + 0x5a

The pipe's node lives on rootfs; `publish_vnode()` creates its FIFO sub node with `create_special_sub_node()` ->
`create_fifo_vnode()`, which fails when memory is short. The error cleanup then walked
`while (subVolume->super_volume != volume)` starting at `subVolume == volume` (rootfs has no layers); the top volume's
`super_volume` is NULL, so it dereferenced NULL (0x18 is `fs_volume::ops`). On layered volumes the same loop also never
deleted the deepest layer's sub vnode when only the special sub node failed.

## Fix
Track the deepest layer whose sub vnode was created and delete from there up to, not including, the volume. pipe()
then returns the error.

## Test (stress-ng)
Seen once in 6 runs of `stress-ng --resources 8 --fork 8 --vm 2 --vm-bytes 90%` on VM 108 (hrev60072_2027 with only
kernel-fork-tls-user-memcpy, i.e. stock VFS code; results/prev-forktls2-fixed-3.txt). With both fixes: 0 panics in 8
runs; 20-run soak: 0 panics, 50 "Failed to reserve" events survived; 3 runs where stress-ng itself did not finish in 220 s, VM up throughout. stress-ng --resources creates pipes, message queues etc. until allocation fails.

## Standards and other OSes
- POSIX.1-2017 pipe(): fails with [EMFILE] or [ENFILE]; an allocation failure must be an error return, not a crash.
- Linux: create_pipe_files() returns -ENFILE when get_pipe_inode()/alloc_pipe_info() fails, and unwinds what it made.
- FreeBSD: kern_pipe() returns ENFILE/ENOMEM on allocation failure after freeing the partial pipe pair.
