# libnetservices: only return cookies valid for the URL

`BHttpRequest` builds its `Cookie` header with `BNetworkCookieJar::UrlIterator`. The iterator walks the cookie lists of the URL's host and of each parent domain, but checks only each cookie's path. So:

- a `Secure` cookie is sent over http://, in clear text, to anyone on the path;
- a host-only cookie (one set without a `Domain` attribute) for example.com is also sent to sub.example.com and to every other subdomain.

RFC 6265 section 5.4, step 1 sends a cookie only when the host matches (exactly, for a host-only cookie), the path matches, and, for a Secure cookie, the connection is secure. `BNetworkCookie::IsValidForUrl()` does all three checks, but nothing called it. This change makes the iterator use it. A new `CookieTest::UrlIteratorMatchTest` covers both cases.


Callers: every `BHttpRequest` with a context. The default context, shared by all requests of an application that don't give their own, is used by Package Kit downloads (pkgman, SoftwareUpdater), HaikuDepot's data downloads and http_streamer. WebPositive is not affected: HaikuWebKit 1.10.0 does its own cookie handling through curl. Haiku has the same code.

## Revert plan

One commit, one line plus a comment in src/kits/network/libnetservices/NetworkCookieJar.cpp: `git revert` it. Nothing depends on it.

## How this was tested

A test program (`sktest`):
- `cookies`: sets `hostonly=1` from http://example.com/, `sec=1; Secure` from https://example.com/ and `p=1; Path=/account`, then lists what the jar's URL iterator returns for four URLs.
- `securecookie`: runs a small HTTP server on 127.0.0.1. It makes a request through `BHttpRequest` that sets `sec=1; Secure`, then a second plain http request, and logs the headers the server saw.

libnetservices was built from main f3139561f5, with and without this change:

| test | main | this change |
|---|---|---|
| cookies for http://example.com/ | `hostonly`, `sec` (Secure), `httpsec` (Secure) | `hostonly` |
| cookies for http://sub.example.com/ | `hostonly` (host-only for example.com), `sec`, `httpsec` | none |
| cookies for http://example.com/account/x | `p`, `hostonly`, `sec`, `httpsec` | `p`, `hostonly` |
| `securecookie`, second request over http:// | `Cookie: sec=1` sent | no `Cookie` header |

(`httpsec` is a Secure cookie set from http://. Main accepts it; that is fixed separately, in "don't let http:// set or overlay Secure cookies".)

Same results on x86_gcc2 hybrid (gcc 2.95.3), x86 and x86_64 (gcc 15), on VMs. The rest of the same suite (URL parsing, auth, redirects, chunked, upload, `file:` URLs, the cookie leak tests, and runs under the guarded heap) was run before and after on all three builds. Nothing else changed. The in-tree CookieTest (src/tests/kits/net/service): all 18 tests pass with this change on x86_gcc2, x86 and x86_64, as they do on main.

**Retest after review.** The new test fails on main and passes with this change. In-tree CookieTest, run with `TZ=EST5EDT` on x86_gcc2 and x86 (VM 109) and x86_64 (VM 108):

- main libnetservices with main's CookieTest: passes.
- main libnetservices with this commit's CookieTest: `UrlIteratorMatchTest` fails (a Secure cookie is returned for http://).
- This commit: all pass.
- All 32 open libnetservices/BUrl branches merged together: all pass.

Assisted-by: Claude Opus 5.5

