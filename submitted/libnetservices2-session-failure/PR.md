# libnetservices2: keep the application alive after a session error

The two threads of a `BHttpSession` threw exceptions for internal errors that nothing caught, so `std::terminate()` ended the whole application.

- If something else in the application closes the socket of a request, only that request fails now. The session does not close that socket again, because its descriptor number may already belong to another file. The small socket object is leaked on purpose in this case.
- If a thread cannot go on (`wait_for_objects()` fails, or one of the session's semaphores is gone), the session is put in a failed state. Queued and new requests end with a `BNetworkRequestError` of the type `SystemError`, as documented for internal errors. If the data thread failed, so do the connected requests. If it was the control thread, they can still finish. Other sessions are not affected.

Running out of memory still ends the application.

This was found by reading the code, not from a crash report. No application in the tree uses libnetservices2 yet, only its tests. Haiku has the same code.

## Revert plan

One commit, in src/kits/network/libnetservices2/HttpSession.cpp only: `git revert` it. Nothing depends on it.

## How this was tested

libnetservices2 was built from main bc482efaa7, with and without this change, on x86 (gcc 15, the x86_gcc2 hybrid VM) and x86_64 (gcc 15, VM). gcc 2.95 cannot build this library. The test program (`nstest`) has its HTTP server in the same team and causes each error on purpose:

- `sockclosed` closes the socket of one request. Main: the application aborts. With this change, that request ends with `SystemError`, another one keeps waiting for its answer, and a new one gets its 200.
- `sockreuse` closes the socket of a request and opens a file that gets the same descriptor number, 20 times per run. With the first version of this change, the session closed that file in 13 to 17 of 20 cases. Now it stays open in all 20, in 3 runs on each architecture.
- `datasem` deletes the data thread's semaphore. Main: the application aborts. With this change, the queued, connected and new requests end with `SystemError`, the session can be deleted, and another session still works.
- `controlsem` deletes the control thread's semaphore. Main: the application aborts. With this change, the connected request gets its 200, the queued, redirected and new ones end with `SystemError`, and another session still works.

Results are the same on both architectures. `sockclosed`, `datasem` and `controlsem` were repeated 5 times on both without a failure. `sockclosed` and `sockreuse` were clean with the guarded heap.

18 older tests (redirects, uploads, timeouts, cancellation) gave the same results as main on both with the first version, together with a second change (#1536). The current version gave the same results as the first one in 22 older tests on x86 and 13 on x86_64; only the semaphore count of one test differed by one between runs, as it does on main.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)

