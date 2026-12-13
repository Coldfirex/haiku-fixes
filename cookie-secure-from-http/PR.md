# libnetservices: don't let http:// set or overlay Secure cookies

A response received over http:// can set a cookie with the `Secure` attribute. It can also replace or shadow an existing Secure cookie by setting a plain cookie with the same name. So anyone on the path of a single plain http request can plant or overwrite a cookie that the application otherwise only sends over https, a session cookie for example.

The RFC 6265 update, draft-ietf-httpbis-rfc6265bis-22, section 5.7 ("Storage Model"), closes both:
- step 13 ignores a cookie whose secure-only flag is set when the request is not over a secure connection;
- step 16 ignores a cookie from a non-secure connection when the cookie store has a Secure cookie of the same name whose domain domain-matches the new cookie's domain (or the other way round), and whose path the new cookie's path path-matches.

This change does both:
- step 13: `BNetworkCookie::ParseCookieString()` refuses a Secure cookie from a URL that is not https;
- step 16: `BNetworkCookieJar::AddCookie(const BString&, const BUrl&)` refuses the cookie. This is the call `BHttpRequest` uses for `Set-Cookie`.

Haiku has the same code. WebPositive is not affected: HaikuWebKit 1.10.0 does its own cookie handling through curl.

The in-tree CookieTest (src/tests/kits/net/service) needed changes:
- Three ExplodeTest rows set Secure cookies from http:// URLs and expected them to be accepted. They now use https://.
- A new row checks that http:// can't set a Secure cookie.
- A new SecureOverwriteTest checks step 16. A Secure cookie `s` with Path=/login, set over https, can't be replaced over http with Path=/login, Path=/login/en or Domain=example.com. `s` with Path=/ and other names are still accepted, and the Secure cookie keeps its value.

## Revert plan

One commit: the two libnetservices files and the test. `git revert` it. Nothing depends on it.

## How this was tested

A test program (`sktest`):
- `cookies` adds `httpsec=1; Secure` from http://example.com/.
- `securecookie` runs a small HTTP server on 127.0.0.1 that answers a `BHttpRequest` with `Set-Cookie: sec=1; Secure`, then logs a second request.

libnetservices was built from main f3139561f5, with and without this change:

| test | main | this change |
|---|---|---|
| `cookies`: add `httpsec=1; Secure` from http:// | accepted (`B_OK`) | refused (`B_BAD_VALUE`, as for other refused cookies) |
| `securecookie`: Secure cookie set by an http:// response | stored, then sent back (`Cookie: sec=1`) | not stored, no `Cookie` header |

Same results on x86_gcc2 hybrid (gcc 2.95.3), x86 and x86_64 (gcc 15), on VMs. The rest of the same suite was run before and after on all three builds. Nothing else changed.

The in-tree CookieTest (UnitTester, built by hand with libnetservices from the same tree): with this change all 19 tests pass on x86_gcc2 and x86, including the updated `ExplodeTest` and the new `SecureOverwriteTest`. On main, those two fail (`ExplodeTest` at the case where a `Secure` cookie comes from http://, and `SecureOverwriteTest` because `s=2` over http:// was not refused with `B_NOT_ALLOWED`), and the other 17 pass. RESULT_X64
.

Assisted-by: Claude Opus 5.5
