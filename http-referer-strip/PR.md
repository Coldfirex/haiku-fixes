# libnetservices: keep credentials and fragment out of the Referer

With the automatic referer on (the default), a redirect sends the full URL of the previous request as `Referer`, including its user name, password and fragment. Following a redirect from `http://user:secret@host/a#frag` sends `Referer: http://user:secret@host/a#frag` to wherever the redirect points. It is also sent when a redirect goes from https to http.

RFC 9110 §10.1.3 says the Referer must not include the userinfo or fragment, and a client should not send it from a secure page to an insecure one. Browsers and curl (`--referer ";auto"`) follow both rules.

This change builds the Referer without userinfo and fragment, and drops it when a redirect moves from https to http. A Referer set with `SetReferrer()` with the automatic referer off is sent as given. Haiku has the same code.

## Revert plan

One commit in src/kits/network/libnetservices/HttpRequest.cpp: `git revert` it. Nothing depends on it.

## How this was tested

A test program (`sktest referer`) runs a small HTTP server on 127.0.0.1 that redirects `/a` to `/b`, requests `http://user:secret@127.0.0.1:PORT/a#frag` and records the headers of both requests:

| | main | this change |
|---|---|---|
| Referer sent with `/b` | `http://user:secret@127.0.0.1:PORT/a#frag` | `http://127.0.0.1:PORT/a` |

The https-to-http case was not tested: there is no TLS test server in this setup. It is a one-condition check on the scheme of the previous URL.

The rest of the same suite (19 tests: URL parsing, cookies, auth, redirects, chunked, upload, 404 handling, plus 2 runs under the guarded heap) was run before and after on all three builds, and again with all five legacy `BHttpRequest` fixes from this audit applied together (they are separate PRs and apply without conflict). Nothing else changed. Results were the same on x86_gcc2 hybrid (gcc 2.95.3), x86 and x86_64 (gcc 15), on VMs; libnetservices was built from main f3139561f5, with and without this change.

Assisted-by: Claude Opus 5.5
