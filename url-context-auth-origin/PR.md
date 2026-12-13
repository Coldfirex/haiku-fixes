# libnetservices: keep context authentications per scheme and port

`BUrlContext` keeps authentications keyed by host and path only. Credentials stored for https://host/x are therefore also sent to http://host/x, in clear text, and to any other port on the host. `HttpRequest` stores an entry when a server answers 401, fills in the request's user name and password, and from then on sends them up front on every request the entry matches. A redirect from https to http on the same host, which a request follows by default, is enough to leak them.

This change keys them by scheme, host and port, which is how RFC 9110 section 11.5 defines a protection space, and then by path (RFC 7617 section 2.2). Looking an authentication up still tries the longest path prefix first, and falls back to the context's empty authentication as before.

Haiku has the same code.

## Revert plan

One commit in src/kits/network/libnetservices/UrlContext.cpp: `git revert` it. Nothing depends on it.

## How this was tested

A test program (`sktest authscope`) runs a small HTTP server on 127.0.0.1 in the same team. With one `BUrlContext`, it stores Basic credentials, then requests the same path over http on the server's port:
1. user1, stored for https on the server's port;
2. user2, stored for http on another port;
3. user3, stored for http on the server's port.

libnetservices was built from main f3139561f5, with and without this change, on x86_gcc2 hybrid (gcc 2.95.3, VM), x86 (gcc 15, same VM) and x86_64 (gcc 15, VM). RESULT_AUTHSCOPE

RESULT_REST

Assisted-by: Claude Opus 5.5
