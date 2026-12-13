# libnetservices: fail a chunked response cut before its last chunk

When the connection closes in the middle of a chunked response, before the last (0 size) chunk, the request ends with `B_OK` and the data received so far, so a truncated download looks complete. The check at end of stream only covered responses with a `Content-Length`.

A chunked body is complete only with its last chunk (RFC 9112 §7.1). This change ends the request with `B_IO_ERROR` when the stream ends before it, as is already done for a body shorter than its `Content-Length`. curl fails the same way ("transfer closed with outstanding read data remaining"), and so does libnetservices2. Haiku has the same code.

A 304 (Not Modified) has no body, even when it says `Transfer-Encoding: chunked` (RFC 9112 section 6.3), so with this check it would fail when the server closes the connection. It now ends at its headers, like a 204 and a response to HEAD. That also fixes a 304 with a `Content-Length`, which already failed on main.


## Revert plan

One commit in src/kits/network/libnetservices/HttpRequest.cpp: `git revert` it. Nothing depends on it.

## How this was tested

A test program (`sktest chunktrunc`) runs a small HTTP server on 127.0.0.1 that sends a chunked response with one 5-byte chunk and then closes the connection without the last chunk. `sktest chunkok` sends a complete one (5 and 6 bytes, then the last chunk) to check that normal transfers still work:

| | main | this change |
|---|---|---|
| `chunktrunc` | `B_OK`, 5 bytes | `B_IO_ERROR`, 5 bytes |
| `chunkok` | `B_OK`, 11 bytes | same |

The rest of the same suite (19 tests: URL parsing, cookies, auth, redirects, chunked, upload, 404 handling, plus 2 runs under the guarded heap) was run before and after on all three builds, and again with all five legacy `BHttpRequest` fixes from this audit applied together (they are separate PRs and apply without conflict). Nothing else changed. Results were the same on x86_gcc2 hybrid (gcc 2.95.3), x86 and x86_64 (gcc 15), on VMs; libnetservices was built from main f3139561f5, with and without this change.

**After review**, retested with `sktest` on x86_gcc2 and x86 (VM 109) and x86_64 (VM 108), libnetservices built from main f3139561f5, the commit first submitted in this PR and the updated commit. Same results on all three:

| Response | main | first submitted | updated commit |
|---|---|---|---|
| 304 with `Transfer-Encoding: chunked` | ok | I/O error | ok |
| 304 with `Content-Length: 5` | I/O error | I/O error | ok |
| 304 with neither | ok | ok | ok |
| chunked body cut before the last chunk | accepted, 5 bytes | I/O error | I/O error |
| complete chunked body | 11 bytes | 11 bytes | 11 bytes |

Assisted-by: Claude Opus 5.5

