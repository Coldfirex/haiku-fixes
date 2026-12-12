# libnetservices: only report upload progress to a listener

When a multipart form contains a file, `BHttpRequest::_SendPostData()` calls `fListener->UploadProgress()` without checking that the request has a listener, so uploading a file with a request made without one crashes. Every other listener call in the file checks for NULL first.

It also passed the size of the next read as the number of bytes sent, and made the call after that read, so the values were not a running total and the last call always reported 0.

This change checks for a listener and reports the running total after each write. `totalSize` starts at 0 in case `GetSize()` fails, since the `ASSERT()` there does nothing in a release build. Haiku has the same code.

## Revert plan

One commit in src/kits/network/libnetservices/HttpRequest.cpp: `git revert` it. Nothing depends on it.

## How this was tested

A test program (`sktest upload*`) runs a small HTTP server on 127.0.0.1 and posts a multipart form with a 6-byte and a 10000-byte file, with and without a listener. The listener records every `UploadProgress()` call:

| | main | this change |
|---|---|---|
| no listener (6 and 10000 bytes) | crash | request OK |
| listener, 6 bytes | `0/6` | `6/6` |
| listener, 10000 bytes | `4096/10000 1808/10000 0/10000` | `4096/10000 8192/10000 10000/10000` |

The rest of the same suite (19 tests: URL parsing, cookies, auth, redirects, chunked, upload, 404 handling, plus 2 runs under the guarded heap) was run before and after on all three builds, and again with all five legacy `BHttpRequest` fixes from this audit applied together (they are separate PRs and apply without conflict). Nothing else changed. Results were the same on x86_gcc2 hybrid (gcc 2.95.3), x86 and x86_64 (gcc 15), on VMs; libnetservices was built from main f3139561f5, with and without this change.

Assisted-by: Claude Opus 5.5
