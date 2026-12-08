# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: libroot: make abort() terminate even when a SIGABRT handler returns

Target: RenkuOS/Source `main`. 1 commit(s), 3 files changed, 162 insertions(+), 1 deletion(-).
Branch: Coldfirex/Source `libroot-abort-reraise`. Part of the stress-ng batch.

### libroot: make abort() terminate even when a SIGABRT handler returns

abort() raised SIGABRT once and then called exit(EXIT_FAILURE). When a
SIGABRT handler returned, or SIGABRT was blocked or ignored, the process
therefore exited normally with status 1 (and ran atexit handlers and
flushed stdio buffers inherited from its parent, which duplicated a
parent's output after fork()).

POSIX requires abort() to cause abnormal process termination unless
SIGABRT is caught and the handler does not return. Do as FreeBSD's libc
does: unblock SIGABRT and raise it, so an installed handler runs; if that
returns, restore the default action, unblock SIGABRT again and raise it
once more. glibc likewise resets SIGABRT to SIG_DFL and re-raises it.

Found with stress-ng 0.21.04 "sigabrt" ("child did not abort as
expected"), which now passes. Adds abort_signal_test, which checks a
handler that returns, one that restores SIG_DFL, SIGABRT blocked, and
SIGABRT ignored: all four ended with exit status 1 before, and are
terminated by SIGABRT now.


## How this was tested

New `abort_signal_test` (handler that returns, handler that restores SIG_DFL, SIGABRT blocked, SIGABRT ignored): all four terminate with SIGABRT. stress-ng `sigabrt` passes.

Whole batch (this and the other stress-ng fixes): full stress-ng regression (all categories) on x86_64 and x86_gcc2 VMs, no panics, only known failures; laptop (x86_64, real hardware): every stressor alone, 111 random mix rounds, 10 reboots. Built on main 398eb8004 for x86_64 and x86_gcc2.

Assisted-by: Claude Opus 5.5
