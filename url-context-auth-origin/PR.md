# libnetservices: keep context authentications per scheme and port

`BUrlContext` keeps authentications keyed by host and path only. Credentials stored for https://host/x are therefore also sent to http://host/x, in clear text, and to any other port on the host. `HttpRequest` stores an entry when a server answers 401, fills in the request's user name and password, and from then on sends them up front on every request the entry matches. A redirect from https to http on the same host, which a request follows by default, is enough to leak them.

This change keys them by scheme, host and port, which is how RFC 9110 section 11.5 defines a protection space, and then by path (RFC 7617 section 2.2). Looking an authentication up still tries the longest path prefix first, and falls back to the context's empty authentication as before.

A second commit fixes that lookup (B40). It cut the path back with `Truncate(FindLast('/'))`, which drops the slash as well: `/dir/x` became `/dir`, then the empty path. So an authentication stored for a directory (`/dir/`) or the root (`/`) was never found for the paths below it, though RFC 7617 section 2.2 says a directory covers them. It now tries `/dir/x`, `/dir/`, `/dir`, `/`, then the origin alone, so one stored for `/dir` is still found as before.

Haiku has the same code.

## Revert plan

Two commits in src/kits/network/libnetservices/UrlContext.cpp: `git revert` the second (lookup) alone, or both. Nothing depends on them.

## How this was tested

A test program (`sktest authscope`) runs a small HTTP server on 127.0.0.1 in the same team. With one `BUrlContext`, it stores Basic credentials, then requests the same path over http on the server's port:
1. user1, stored for https on the server's port;
2. user2, stored for http on another port;
3. user3, stored for http on the server's port.

libnetservices was built from main f3139561f5, with and without this change, on x86_gcc2 hybrid (gcc 2.95.3, VM), x86 (gcc 15, same VM) and x86_64 (gcc 15, VM). Results, the same on all three builds: with main, requests 1 and 2 sent user1's and user2's credentials, which were stored for https and for another port. With this change only request 3 sends credentials, user3's.


The rest of the same suite was run before and after on all three builds: 28 other tests (URL parsing, cookies, auth, redirects, chunked, upload, 404 handling, file URLs) plus 3 runs under the guarded heap. Nothing else changed apart from heap addresses, thread IDs and the request count of the time-bound `loop401` test.


A second test (`sktest authdir`) stores Basic credentials for `/dir/`, `/` and `/dir` in a fresh context each, and requests `/dir/x`, `/y` and `/dir/z`. Results, the same on all three builds: with main, and with the first commit alone, `/dir/x` and `/y` were sent without credentials, and only `/dir/z` got its own. With both commits each request gets the credentials stored for it: user4, user5 and user6.


Assisted-by: Claude Opus 5.5
