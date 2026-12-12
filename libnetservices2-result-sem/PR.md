# libnetservices2: delete the result semaphore with the result

`HttpResultPrivate` creates a semaphore for every request, and nothing deleted it, so each request left a kernel semaphore behind for the life of the team. 200 requests left 200 semaphores, and an application that keeps making requests eventually runs out of them.

This change deletes the semaphore in a destructor. The object is shared between the `BHttpResult` and the session's request through a `shared_ptr`, so it is destroyed only when both are done with it, and nothing can still be waiting on the semaphore. Copying the object is now not allowed, because a copy would delete the same semaphore twice. Nothing copies it today.

Haiku has the same code. libnetservices2 has no in-tree users yet; apps link it statically, so they need a rebuild to pick this up.

## Revert plan

One commit, in the private header src/kits/network/libnetservices2/HttpResultPrivate.h: `git revert` it. Nothing depends on it.

## How this was tested

A test program (`nstest semleak`) runs a small HTTP server on 127.0.0.1. It counts the team's semaphores with `get_next_sem_info()` before and after 200 completed requests. libnetservices2 was built from main f3139561f5, with and without this change:

| | stock | this change |
|---|---|---|
| x86_64, gcc 15 (VM) | 7 before, 207 after | 7 before, 8 after (7 with the other two fixes too) |
| x86, gcc 15 (VM) | 7 before, 207 after | 7 before, 8 after (7) |

libnetservices2 needs C++17 and is not built with gcc2. The whole libnetservices2 suite (14 tests) was run with this and the two other libnetservices2 fixes applied together, and with each fix alone. Only the tests for the bugs fixed changed.

Assisted-by: Claude Opus 5.5
