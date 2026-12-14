# libnetservices: don't read past a status line without a reason phrase

`BHttpRequest::_ParseStatus()` accepts a status line of 12 characters or more, then copies the reason phrase from offset 13 with a length of `Length() - 13`. The reason phrase is optional (RFC 9112 §4), and servers do send `HTTP/1.1 200` with nothing after the code. For that line the length is -1, and `BString::CopyInto()` reads on past the end of the line: the status text is heap garbage, and under the guarded heap the read hits the guard page and the team crashes.

This change copies the reason phrase only when there is one, and clears the status text otherwise. curl and browsers accept a status line without a reason phrase. Haiku has the same code.

## Revert plan

One commit in src/kits/network/libnetservices/HttpRequest.cpp: `git revert` it. Nothing depends on it.

## How this was tested

A test program (`sktest status12`) runs a small HTTP server on 127.0.0.1 that answers `HTTP/1.1 200` (no reason phrase) with a 2-byte body, and prints the status code and status text. It was run normally and under the guarded heap (`LD_PRELOAD=libroot_debug.so MALLOC_DEBUG=g`):

| | main | this change |
|---|---|---|
| status text | 2 bytes of heap garbage (`ng`) | empty |
| guarded heap | crash: the read hits the guard page after a 21-byte allocation | request OK, status 200 |

The rest of the same suite (19 tests: URL parsing, cookies, auth, redirects, chunked, upload, 404 handling, plus 2 runs under the guarded heap) was run before and after on all three builds, and again with all five legacy `BHttpRequest` fixes from this audit applied together (they are separate PRs and apply without conflict). Nothing else changed. Results were the same on x86_gcc2 hybrid (gcc 2.95.3), x86 and x86_64 (gcc 15), on VMs; libnetservices was built from main f3139561f5, with and without this change.

Assisted-by: Claude Opus 5.5
