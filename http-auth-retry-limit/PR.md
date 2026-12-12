# libnetservices: retry a 401 with credentials only once

With a user name set (`SetUserName()`), every 401 answer stores the credentials and starts the request over, and nothing counts the attempts. A server that keeps answering 401 (a wrong password, or credentials it does not accept) makes the request loop forever, sending the credentials again and again.

This change retries once after the credentials have been sent. A second 401 for the same URL ends the request with that 401, as curl does. A followed redirect allows one retry again for the new URL, and the redirect limit still bounds the whole request. Haiku has the same code.

## Revert plan

One commit in src/kits/network/libnetservices/HttpRequest.cpp: `git revert` it. Nothing depends on it.

## How this was tested

A test program (`sktest loop401`) runs a small HTTP server on 127.0.0.1 that always answers 401 with `WWW-Authenticate: Basic`, makes a request with `SetUserName()` and `SetPassword()`, and stops it after 5 s. `sktest credredirect` checks that a retry is still made after a redirect: the server redirects to another host name, which answers 401 until it gets credentials.

On x86_64, an uninitialized option bit (fixed in a separate PR, "libnetservices: initialize the HTTP stop-on-error option") ends a request at the first 401, which hides this bug. So it was also tested on top of that fix:

| | main | this change |
|---|---|---|
| `loop401`, x86_gcc2 and x86 | still looping after 5 s: 3890-3945 requests | ends with 401 after 2 requests |
| `loop401`, x86_64, with the stop-on-error fix | still looping after 5 s: 3881 requests | ends with 401 after 2 requests |
| `credredirect` (with the stop-on-error fix on x86_64) | OK after 3 requests, the last with `Authorization` | same |

The rest of the same suite (19 tests: URL parsing, cookies, auth, redirects, chunked, upload, 404 handling, plus 2 runs under the guarded heap) was run before and after on all three builds, and again with all five legacy `BHttpRequest` fixes from this audit applied together (they are separate PRs and apply without conflict). Nothing else changed. Results were the same on x86_gcc2 hybrid (gcc 2.95.3), x86 and x86_64 (gcc 15), on VMs; libnetservices was built from main f3139561f5, with and without this change.

Assisted-by: Claude Opus 5.5
