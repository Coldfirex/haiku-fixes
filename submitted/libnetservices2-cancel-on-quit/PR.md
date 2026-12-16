# libnetservices2: end all requests when a session is deleted

Deleting the last `BHttpSession` object cancels its requests. Two steps of that could go wrong:

- **A request was left without a result.** The control thread connects a request and puts it in a queue for the data thread. A request still in that queue when the session was deleted was destroyed without an error, so `BHttpResult::Body()` and the other accessors waited forever. Its destructor also decreased a connection counter in a map that had already been freed. Now these requests end with `BNetworkRequestError::Canceled`, as documented, and the queue is emptied while the counters still exist.
- **The session could be freed too early.** `wait_for_thread()` can return `B_INTERRUPTED`, because waiting for a thread also resumes it, and that interrupts a wait the thread is just starting. The control thread could then end before the data thread, which went on using the deleted session. The two waits are now repeated.

No application in the tree uses libnetservices2 yet, only its tests. Haiku has the same code.

## Revert plan

One commit, in src/kits/network/libnetservices2/HttpSession.cpp only: `git revert` it. Nothing depends on it.

## How this was tested

libnetservices2 was built from main bc482efaa7, with and without this change, on x86 (gcc 15, the x86_gcc2 hybrid VM) and x86_64 (gcc 15, VM). gcc 2.95 cannot build this library. The test program (`nstest`) has its HTTP server in the same team.

- `quitqueue` holds one request in the data thread's queue while the session is deleted. Main: the request never completed in 20 of 20 runs on x86, and in 19 of 20 on x86_64. With this change, it was canceled in all 20 on both.
- `quitstress` deletes 300 sessions per run, each with 6 requests, after 0 to 4 ms. Requests that never completed: on main 19,659 in 15 runs on x86 and 18,684 in 15 runs on x86_64. With this change: 0 in 40 runs on each, with no crash or hang.
- With the guarded heap (`MALLOC_DEBUG=g`), main stops with a use after free on both. With this change, 12 runs of `quitstress` were clean on x86. On x86_64, 12 runs were clean together with a second change (#1537). With this change alone, the first two attempts ended in a kernel panic of the test VM (a socket reference count in the network stack), which is being looked at separately. The round was then repeated: 150 runs with the stock TCP module and 12 with a modified one were all clean, with no panic and no request left without a result.
- The early return of `wait_for_thread()`: a small program with two nested waits got it in 6 of 3000 rounds on x86, and in 13 to 19 of 3000 on x86_64. The crash it causes here is rare. It was seen twice in 9 runs on x86 with only the first fix applied, not in the runs of main above.
- 18 older tests (redirects, uploads, timeouts, cancellation) gave the same results as main on both, with both changes applied.

Assisted-by: Claude Opus 5.5
