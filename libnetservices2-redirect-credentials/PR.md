# libnetservices2: drop credentials on a redirect to another origin

**Depends on #1305** (same redirect constructor); this branch is on top of it.

When `BHttpSession` follows a redirect, it re-sends the request with everything set on it. That includes the Basic credentials from `SetAuthentication()`, and the optional fields from `SetFields()`, which may hold an `Authorization` or a `Cookie` field. So a redirect from http://a.example/ to http://b.example/, or from https to http, gives b.example the credentials, in clear text.

With this change, on a redirect to another origin (scheme, host or port), the request's authentication is cleared, and any `Authorization` and `Cookie` fields are removed. Other fields are kept, and a redirect to the same origin keeps everything.

curl does the same with credentials and with these custom headers. Since 7.83.0 (CVE-2022-27776), it also compares port and protocol. In the Fetch standard's HTTP-redirect fetch, "the moment another origin is seen after the initial request, the `Authorization` header is removed".

Haiku has the same code.

## Revert plan

One commit in src/kits/network/libnetservices2/HttpSession.cpp: `git revert` it. #1305 does not depend on it.

## How this was tested

A test program (`nstest`) runs a small HTTP server on 127.0.0.1 in the same team. libnetservices2 was built from main f3139561f5 plus #1305, with and without this change, on x86 (gcc 15, the x86_gcc2 hybrid VM) and x86_64 (gcc 15, VM).

- `authredirect`: `SetAuthentication()`, then a redirect from 127.0.0.1 to `localhost` (another host). RESULT_AUTHREDIRECT
- `fieldredirect`: `Authorization`, `Cookie` and `X-Other` fields, the same redirect. RESULT_FIELDREDIRECT
- `authsame`: `SetAuthentication()`, a redirect to another path on the same origin. RESULT_AUTHSAME

RESULT_UT

RESULT_REST

Assisted-by: Claude Opus 5.5
