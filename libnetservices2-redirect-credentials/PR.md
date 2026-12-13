# libnetservices2: drop credentials on a redirect to another origin

**Depends on #1305** (same redirect constructor); this branch is on top of it.

When `BHttpSession` follows a redirect, it re-sends the request with everything set on it. That includes the Basic credentials from `SetAuthentication()`, and the optional fields from `SetFields()`, which may hold an `Authorization` or a `Cookie` field. So a redirect from http://a.example/ to http://b.example/, or from https to http, gives b.example the credentials, in clear text.

With this change, on a redirect to another origin (scheme, host or port), the request's authentication is cleared, and any `Authorization` and `Cookie` fields are removed. Other fields are kept, and a redirect to the same origin keeps everything.

curl does the same with credentials and with these custom headers. Since 7.83.0 (CVE-2022-27776), it also compares port and protocol. In the Fetch standard's HTTP-redirect fetch, "the moment another origin is seen after the initial request, the `Authorization` header is removed".

Haiku has the same code.

## Revert plan

One commit in src/kits/network/libnetservices2/HttpSession.cpp: `git revert` it. #1305 does not depend on it.

## How this was tested

A test program (`nstest`) runs a small HTTP server on 127.0.0.1 in the same team. libnetservices2 was built from main f3139561f5, and from main with #1305 and this change, on x86 (gcc 15, the x86_gcc2 hybrid VM) and x86_64 (gcc 15, VM). Each test follows a single redirect, which main already follows, so the difference is this change.

- `authredirect`: `SetAuthentication()`, then a redirect from 127.0.0.1 to `localhost` (another host). With main, the server saw `origuser:origpass` sent to `localhost` too. With this change the second request has no Authorization field. Same on both builds.

- `fieldredirect`: `Authorization`, `Cookie` and `X-Other` fields, the same redirect. With main, `localhost` received the `Authorization` and `Cookie` fields along with `X-Other`. With this change it receives only `X-Other`. Same on x86 and x86_64.

- `authsame`: `SetAuthentication()`, a redirect to another path on the same origin. The same with and without this change: the credentials go with both requests, which stay on the same origin.


The in-tree libnetservices2 tests (ExclusiveBorrowTest, HttpProtocolTest and HttpTest: 10 tests) all pass on both builds, on a tree with every libnetservices2 fix from this audit and #1276, which they need to compile. They also all pass on main with #1276.


The whole `nstest` suite (23 tests) was also run on both builds with every libnetservices2 fix from this audit applied together. Each difference from main was the one a fix is for. The tests that no fix targets (`slowupload`, `authsame`, `stall`, `bigzip`, `locale`, `chunkcl`) gave the same results as on main.


Assisted-by: Claude Opus 5.5
