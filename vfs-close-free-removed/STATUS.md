# vfs: free a removed file on its last close() directly

Status (2026-12-20): written, not tested yet. Branch ufree (5f98b931f5) on bc93-fix = main 5e6e94a9e7 + block cache
v3 + #1593 + #1615; the change itself applies to main alone (3 files, +26/-6). Patch in this folder.

## Found by
fat-revio-enospc (1 s samples): with stress-ng revio 2 on a 4 GiB FAT disk and revio 2 on /boot, the FAT disk filled
with removed, closed 512 MiB files the vnode undertaker had not freed yet, and revio failed with ENOSPC (32-bit).

## Cause
dec_vnode_ref_count() frees a removed vnode directly only with alwaysFree or reenter; the last put_fd() of a
userland close() reaches it through file_free_fd() -> put_vnode() with neither, so the node is queued for the vnode
undertaker (bc46fb3e9a, Haiku Aug 2026: freeing from "some random thread that called put_vnode" caused deadlocks,
#20234 there). The undertaker is one thread for all volumes; while it waits in one file system (BFS remove waiting
for the journal), removed files elsewhere keep their blocks.

## Fix
close_fd_index() gets userClose (true from the close() and close_range() syscalls, false from _kern_close(),
socket.cpp, team teardown). If the slot's reference is the descriptor's last one, it sets O_FREE_DIRECTLY (new
kernel-only open mode bit 0x40000000, next to O_DISCONNECTED 0x80000000; userland O_ flags end at 0x00400000).
file_free_fd() then calls dec_vnode_ref_count(vnode, alwaysFree = removed, false): a removed node is freed in the
closing thread, which holds no locks (as for a removed node freed through the FS's own put in unlink()). Everything
else still queues: put_fd() from the I/O-finished hook (vfs_request_io.cpp, scsi notifier thread: the
vfs-notifier-vnode-free deadlock), the page writer, team teardown (Team::~Team() can run in any thread that drops
the last team reference), kernel close.

## Checks done by reading (2026-12-20)
- No new reference after remove_fd(): the slot is gone; other holders (dup'd slots, I/O in flight, get_fd() users)
  already count in ref_count, so ref_count == 1 means this put is the last. If it is not, the flag is not set.
- O_DISCONNECTED path in put_fd() (fd_free on a non-last put): the flag is never set there (needs ref_count 1).
- alwaysFree with a reference left (mmap: VMVnodeCache holds one): the lock-free path returns early, no change.
- IsRemoved() read without the vnode lock: the flag is never cleared; a racing removal only means the old (queued)
  way is taken.
- reenter stays false: the file system's remove_vnode hook sees an outside call, as from the undertaker.
- fd.h is only included from C++ (default argument).

## Duplicate check (2026-12-20)
RenkuOS PRs (undertaker, file_free_fd, ENOSPC FAT, unlinked open file space): only my #1657, #1311, #1361 (other
vnode changes). Haiku master vfs.cpp (latest 2c9bb44079, 2026-12-19): file_free_fd() still put_vnode(). Haiku
70b8f1fd7d (2026-12-18) stops "is busy!" lines for removed vnodes: related, not the same. air/OS master 1e61734c7a
and R5OS 9e54dccd99 (both kernel trees): the same undertaker and file_free_fd() -> put_vnode().

## Next
A/B on VM 109 (ufx.sh: base bc93-fix vs + this, ut1-remote.sh, 3 runs each), then x86_64, then a wide soak (fd-heavy
stress-ng: filerace, dentry, open, dup, fork with fds) on both archs, REVIEW.md, real hardware.

## 32-bit A/B, 2026-12-20 (VM 109 x86_gcc2, spinning disk; ufx.sh, ut1-remote.sh, 3 runs each)
Base = main 5e6e94a9e7 + block cache v3 (bc93-fix), kernel 804281ad; fix = base + this patch, kernel a598646c
(O_FREE_DIRECTLY in vfs.cpp 0/1; close_fd_index 0x105/0x138 bytes in nm). Same bfs 03eb478a and fat d6c6fd38.
Each run: revio on the 4 GiB FAT volume alone (10 min), then FAT + /boot together (10 min), 1 s samples.
FAT + /boot phase, FAT instances failed / lowest FAT free (clusters, start 915449):
- base: 2/2 min 358125, 1/2 min 522232, 2/2 min 653304 (one ENOSPC, the rest EINTR in ftruncate)
- fix:  0/2 min 784376, 0/2 min 653304, 1/2 min 653304 (EINTR in ftruncate)
FAT alone: failures in both (base 1, 2, 0 of 2; fix 2, 1, 0 of 2), all EINTR in ftruncate: a separate
issue, not the undertaker (FAT free never drops below one live file there). /boot instances passed 6/6 in both.
So with the fix, FAT space no longer drops below what the live files hold, and the only ENOSPC was on base.
checkfs -c /boot exit 0 before every run (0 not allocated, 0 already set; "1060454 blocks could be freed" is the
same on every run and on the stock image). No panics, no hangs. VM rolled back, snapshot deleted.
Evidence: evidence/ab-ufx-109-x86_gcc2-2026-12-20.txt.

## x86_64 A/B, 2026-12-20 (VM 110, a clone of VM 108's base on the same NVMe; ufx110.sh, 3 runs each)
Base = main 5e6e94a9e7 + block cache v3 (bc93-fix), kernel b5b51555; fix = + this patch, kernel 3b3ed25a
(O_FREE_DIRECTLY 0/1; close_fd_index 0x116/0x146 bytes in nm). Same bfs 83642875, fat d9ca9897.
Lowest FAT free (clusters, start 1046522) and FAT instance failures, FAT alone / FAT + /boot:
- base: min 129016 (ENOSPC + EINTR, 2/2 failed) / 522232 (1/2); 653304 (1/2) / 653304 (0/2); 653304 (0/2) / 653304 (1/2)
- fix:  653304 (0/2) / 784376 (1/2); 653304 (2/2) / 784376 (1/2); 653304 (1/2) / 653304 (1/2)
Every fix failure is EINTR from ftruncate; the only ENOSPC (and the only drop far below the live files) is base1.
/boot instances passed 6/6 in both. checkfs -c /boot exit 0 before every run (0 not allocated, 0 already set).
No panics, no hangs. VM rolled back, snapshot deleted, VM stopped.
So on x86_64 the ENOSPC is rarer than on 32-bit (1 of 3 base runs), and the fix shows none; the EINTR failures
are the same in both and hide part of the picture. Evidence: evidence/ab-ufx110-x86_64-2026-12-20.txt.

## Next
Find the EINTR from ftruncate on FAT (both kernels, both archs; separate issue, may be its own fix), then rerun
both A/Bs without that noise; wide fd soak on both archs; REVIEW.md; real hardware.
