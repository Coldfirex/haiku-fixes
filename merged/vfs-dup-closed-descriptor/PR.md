# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: vfs: don't let dup() reopen a descriptor that was closed meanwhile

Target: RenkuOS/Source `main`. 1 commit(s), 3 files changed, 45 insertions(+), 10 deletions(-).
Branch: Coldfirex/Source `vfs-dup-closed-descriptor`. Part of the stress-ng batch.

### vfs: don't let dup() reopen a descriptor that was closed meanwhile

dup(), fcntl(F_DUPFD) and dup_foreign_fd() look a descriptor up with get_fd(), drop the I/O context lock, and insert it into a new slot with new_fd(), which increments its open count. If another thread close()s the old FD in between, the open count drops to 0 and the close hook runs; new_fd() then raised the count to 1 again and published the closed descriptor. Closing the new FD ran the close hook a second time.

For a raw IPv4 or IPv6 socket that is "ASSERT FAILED (DoublyLinkedList.h): fFirst != NULL && fLast != NULL ..." in ipv4_close()/ipv6_close(): the second close removes the raw socket from sRawSockets again (the first close already deleted it). For a file, the file system's close hook is called twice for one cookie.

Found with the stress-ng close stressor (once its own stack overflow is fixed), which dup()s the FD it races close() on from several threads: on a 2-CPU VM, 3 panics in 10 runs of --close 2. A debug check in close_fd() saw the close hook of one descriptor run twice in every run, within seconds.

POSIX dup() returns a new FD for the same open file description, and fails with EBADF if fildes is not a valid open file descriptor: a dup() racing with close() may fail, but must not hand out a closed description. Linux installs a new reference to the struct file, which is released only when the last reference goes (fget()/fd_install()); FreeBSD's dup does the same with its file references (fhold()).

Insert duplicates with dup_fd_etc(), which increments the open count only while it is not 0, and fails with B_FILE_ERROR otherwise. dup2() already looks up and inserts under one lock.


## Revert plan

Revert fae5e87. Nothing else depends on it.

## How this was tested

stress-ng `close`: stock VM 108 panicked 3/10 (ipv4 raw close twice, after dup() of a descriptor being closed); patched 0/20; dup, fcntl, pipeherd pass.

Whole batch (this and the other stress-ng fixes): full stress-ng regression (all categories) on x86_64 and x86_gcc2 VMs, no panics, only known failures; laptop (x86_64, real hardware): every stressor alone, 111 random mix rounds, 10 reboots. Built on main 398eb8004 for x86_64 and x86_gcc2.

Assisted-by: Claude Opus 5.5
