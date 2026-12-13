# libnetservices: match IP address cookie domains exactly

RFC 6265 section 5.1.3 lets a cookie's domain match a host as a parent domain only when the host is a name, never an IP address. `BNetworkCookie` matched by suffix for IP addresses too, as two FIXMEs in the code say. So a server at 10.0.0.1 could set a cookie with `Domain=0.0.1`, and the cookie jar then sent it to every address ending in `.0.0.1`. When asked for the cookies of an IP address, the jar also looked up its "parent domains" (`0.0.1`, `0.1`, `1`).

This change treats a host as an IP address when it is in brackets (IPv6; `BUrl::Host()` keeps them) or when its last label is a number. That second test is the "ends in a number" rule of the WHATWG URL standard, which browsers use. Such a host matches only itself, both when a cookie is set and when cookies are chosen for a request, and the jar no longer looks up parent domains for it. The public suffix FIXME is unchanged.

Callers: every `BHttpRequest` with a context, including the default context shared by Package Kit downloads (pkgman, SoftwareUpdater), HaikuDepot's data downloads and http_streamer. WebPositive is not affected: HaikuWebKit 1.10.0 does its own cookie handling through curl. Haiku has the same code.

## Revert plan

One commit, in src/kits/network/libnetservices (NetworkCookie.cpp, NetworkCookieJar.cpp, NetworkCookieJarPrivate.h) and the cookie test: `git revert` it. Nothing depends on it.

## How this was tested

A new `CookieTest::IpAddressDomainTest` checks the three cases above (setting, matching, and the jar lookup) and that a name still matches its subdomains. The in-tree CookieTest was built as a UnitTester add-on, with the new test, against libnetservices from main f3139561f5 and from main with this change, on x86_gcc2 hybrid (gcc 2.95.3, VM), x86 (gcc 15, same VM) and x86_64 (gcc 15, VM). With main, `IpAddressDomainTest` fails at its first check: the cookie with `Domain=0.0.1` from 10.0.0.1 is accepted. The other 18 tests pass. With this change all 19 pass. Same on x86_gcc2 and x86; RESULT_X64


Assisted-by: Claude Opus 5.5
