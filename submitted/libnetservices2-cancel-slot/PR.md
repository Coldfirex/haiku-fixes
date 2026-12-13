# libnetservices2: cancel the request that was asked for

To cancel a request, the data thread of `BHttpSession` marks it in its wait list. It found the entry by counting through `connectionMap`, which is ordered by socket. But new requests are appended to the wait list as they come, and the list is only put back in map order at the end of a round.

So suppose a cancel was handled in the same round as a newer request with a lower socket number, for example one that reused the descriptor of a finished request. The mark then went on another request's entry: the wrong request was cancelled, and the one asked for went on.

This change finds the entry by the request's socket instead.

Haiku has the same code.

## Revert plan

One commit, in src/kits/network/libnetservices2/HttpSession.cpp only: `git revert` it. Nothing depends on it.

## How this was tested

A test program (`nstest cancelslot`) does the following against a local server that holds every connection open:
1. Starts requests P and C, then cancels P, which frees its socket.
2. Suspends the session's data thread.
3. Starts request N, which gets P's old, lower socket, and cancels C.
4. Resumes the data thread, so N and the cancel are handled in the same round.

C should then end as cancelled, and N should still be waiting. libnetservices2 was built from main f3139561f5, with and without this change, on x86 (gcc 15, VM) and x86_64 (gcc 15, VM), three runs each; gcc 2 cannot build libnetservices2. Results, the same in all three runs on both builds: with main, cancelling C cancelled N instead, and C was still running 2 s later. With this change C ends as cancelled and N is still waiting.


**After review**, retested with `nstest cancelslot`: request P holds the only connection slot, C and then N wait for it, C is cancelled, then P. libnetservices2 was built from main f3139561f5, and from main with all 14 open libnetservices2 branches merged (including the updated commit), on x86 (VM 109) and x86_64 (VM 108); libnetservices2 needs C++17, so there is no x86_gcc2 build. Same results on both:

| Request | main | with the change |
|---|---|---|
| C, cancelled | never completes | ends as canceled |
| N, not cancelled | ends as canceled | still waiting |

Assisted-by: Claude Opus 5.5

