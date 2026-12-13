# libnetservices: match a cookie path against the whole request path

`BNetworkCookie::IsValidForPath()` cut the request path back to its directory before matching. So a cookie with `Path=/account` was not sent with a request for `/account`, only for `/account/` and below. A site that sets `Path=/account` and links to `/account` loses its cookie there (a login that seems not to stick, for example). A URL with an empty path (`http://example.com`) had the same problem when checked directly: `IsValidForUrl()` and `IsValidForPath("")` matched no cookie, not even one with `Path=/`. The cookie jar was not affected there: its URL iterator already uses `/` for an empty path.

RFC 6265 section 5.1.4 matches the cookie path against the request path itself: "The cookie-path and the request-path are identical", or the cookie path is a prefix that ends at a `/`. This change does that, and treats an empty request path as `/`. The setting side (the default path of a cookie without a `Path` attribute, which does use the directory) is not changed.

Haiku has the same code. WebPositive is not affected: HaikuWebKit 1.10.0 does its own cookie handling through curl.

## Revert plan

One commit in src/kits/network/libnetservices/NetworkCookie.cpp: `git revert` it. Nothing depends on it.

## How this was tested

A test program (`sktest cookies`) sets `p=1; Path=/account` from http://example.com/account and lists what the jar's URL iterator returns for http://example.com/account and http://example.com/account/x. libnetservices was built from main f3139561f5, with and without this change:

| URL | main | this change |
|---|---|---|
| http://example.com/account | no `p` | `p=1` |
| http://example.com/account/x | `p=1` | `p=1` |

A second test (`sktest cookieemptypath`) covers a URL with an empty path, which RFC 6265 section 5.1.4 treats as `/`. A cookie `root=1; Path=/` was not valid for http://example.com with main (`IsValidForUrl()` and `IsValidForPath("")` false); with this change both are true. `IsValidForPath("/")` is true either way.

Same results on x86_gcc2 hybrid (gcc 2.95.3), x86 and x86_64 (gcc 15), on VMs. The rest of the same suite (URL parsing, auth, redirects, chunked, upload, `file:` URLs, the other cookie tests, and runs under the guarded heap) was run before and after on all three builds. Nothing else changed. The in-tree CookieTest (src/tests/kits/net/service), whose PathMatchingTest covers prefix and boundary cases: all 18 tests pass with this change on x86_gcc2, x86 and x86_64, as they do on main.

Assisted-by: Claude Opus 5.5
