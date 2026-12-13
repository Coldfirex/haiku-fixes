# libroot: make abort() terminate even when a SIGABRT handler returns

Commit message(s), which give the problem, the stress-ng test, POSIX and Linux/FreeBSD behaviour, and the test evidence:

## libroot: make abort() terminate even when a SIGABRT handler returns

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


