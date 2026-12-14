# T: iterative I/O nests per 8 file vecs (kernel stack overflow)

Found 2026-12-14: laptop double fault during stress-ng --filerace on a BFS
volume in a disk image file (photos and analysis in ../filerace/).

Cause: do_iterative_fd_io_iterate() schedules 8 file vecs; a device without
io() (disk image's devfs file device) completes them in synchronous_io(),
whose SetStatusAndNotify() -> IORequest::NotifyFinished() calls the
iteration callback again on the same stack: one nesting round per 8 vecs.

Branch vfs-iterative-io-recursion (228860541b, on d2b9176d6e): the running
call loops for the next iteration; atomic idle/running/again state hands
over from nested or other-thread completions; cookie reference count so the
scheduling call can still use it after the request finished.

Checks done: RenkuOS PRs (do_iterative_fd_io, vfs_request_io, iterative,
stack overflow): none. Haiku master: same code (its only later changes are
VnodeIO's write_pages fallback, ec56a4d918 / e8d6eb4b67). Only user of the
iteration callback is this file.

Reproducer: frag.c <dir> <extents> (file of N separate 4 KiB runs, rewrite,
fsync) inside a BFS image volume. Compiles clean (gcc -Wall -Wextra).

To do: build kernel (x86_64 + gcc2), reproduce on stock (expect double
fault at a few hundred extents, under snapshot), confirm fixed, filerace
on image + real disk, stress (fsync heavy, page writer), review, PR.
