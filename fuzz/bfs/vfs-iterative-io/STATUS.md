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

2026-12-14 19:50 review (completeness, by reading IORequest.cpp):
- NotifyFinished() calls ResetStatus() before the callback; a deferred
  callback returns B_OK without sub requests and NotifyFinished() just
  returns, as when sub requests were scheduled: the running call then
  schedules them. OK.
- Request finishes inside a nested call (remaining 0, or the zeroed sparse
  vecs path calling SetStatusAndNotify(B_OK)): the finished callback puts
  the request's cookie reference; the running call's own reference keeps
  the cookie until it returns. The scheduling loop does not touch the
  request after the last vfs_vnode_io() (next pointer read before). OK.
- Error/partial in a later iteration run by the first call: returned to
  do_iterative_fd_io(), which SetStatusAndNotify(error)s it (fStatus is 1
  again after ResetStatus()); same result as NotifyFinished()'s own path.
- Completion on another thread while the first call runs: CAS to AGAIN,
  the running call loops; if the running call went IDLE first, the
  completion thread takes RUNNING and iterates itself (old behaviour).
- frag.c made C89 (gcc2 is C89 by default); still clean with gcc -Wall.

2026-12-14 19:46 VM 109 booked, snapshot tclaude. Own clone ~/tk at
c95e3026c6 (last main commit before the 2732 nightly build); kernel_x86
built stock and + T from the same tree, so only T differs.
