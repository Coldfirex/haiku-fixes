# libnetservices: initialize the HTTP stop-on-error option

`BHttpRequest::_ResetOptions()` sets every option except `fOptStopOnError`, a one-bit field, so it holds whatever was on the heap. When it reads as set, any response with a status of 400 or above stops the request: the body is dropped and the request ends with `B_INTERRUPTED` instead of its result (a 404 does not give `B_RESOURCE_NOT_FOUND`). Whether it is set changes between builds and runs. On an x86_64 VM it was set for the first request every time.

This change defaults it to false, which is what `SetStopOnError()` documents. Both constructors call `_ResetOptions()`.

Affected callers are those that don't call `SetStopOnError()` themselves: Package Kit `FetchFileJob` (pkgman, SoftwareUpdater), HaikuDepot's `WebAppInterface`, and websearchfs. `HTTPMediaIO` and HaikuDepot's `AbstractServerProcess` set the option explicitly and are not affected. Haiku has the same code.

## Revert plan

One commit, one line in src/kits/network/libnetservices/HttpRequest.cpp: `git revert` it. Nothing depends on it. After a revert, the option is uninitialized again.

## How this was tested

A test program (`sktest notfound`) runs a small HTTP server on 127.0.0.1 that answers 404 with an 8-byte body. It makes 10 requests without `SetStopOnError()`. Before each request it fills a freed block of `sizeof(BHttpRequest)` with 0xff, then with 0x00, so the uninitialized bit reads the same way on every build. The expected result is `B_RESOURCE_NOT_FOUND`, code 404 and the 8 bytes of body. libnetservices was built from main f3139561f5, with and without this change:

| | stock, 0xff | stock, 0x00 | this change, 0xff | this change, 0x00 |
|---|---|---|---|---|
| x86_64, gcc 15 (VM) | 6/10 | 9/10 | 10/10 | 10/10 |
| x86_gcc2 hybrid, gcc 2.95.3 (VM) | 0/10 | 10/10 | 10/10 | 10/10 |
| x86 (gcc 15, same VM) | 10/10 | 10/10 | 10/10 | 10/10 |

The failing stock requests end with "Interrupted system call", code 404 and 0 bytes.

The rest of the same suite was also run before and after on all three builds: 15 other tests (URL parsing, cookies, auth, redirects, chunked, upload) and 2 runs under the guarded heap. Nothing else changed, except on x86_64, where the 401-loop and credential-redirect tests had been cut short at the first 401 by this bug; they now run as on the other builds.

Assisted-by: Claude Opus 5.5
