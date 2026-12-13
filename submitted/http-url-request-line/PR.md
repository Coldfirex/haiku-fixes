# libnetservices: do not send a URL that would split the request

`BHttpRequest` writes the URL's host, path and query into the request line and the `Host` field as they are. Parsing a URL string refuses spaces, tabs, CR and LF, but `BUrl::SetHost()`, `SetPath()` and `SetRequest()` accept anything. An application that builds a URL from untrusted parts can therefore add header lines, or a whole second request, to what is sent. Through a proxy, the host is not even resolved first.

This change fails the request with `B_BAD_VALUE` when the host, path or query holds a space or a control character. RFC 9112 section 3 allows neither in a request line. The check runs for every request in the redirect loop, so redirect targets are checked too. Raw bytes of 0x80 and above still pass, as before.

Haiku has the same code. libnetservices2 has the same problem; a separate PR fixes it there.

## Revert plan

One commit in src/kits/network/libnetservices/HttpRequest.cpp: `git revert` it. Nothing depends on it.

## How this was tested

A test program (`sktest urlsplit`) runs a small HTTP server on 127.0.0.1 in the same team. It sets the path `/a HTTP/1.1\r\nX-Injected: yes\r\nX-Pad: /a` with `SetPath()`, makes the request, and prints what the server received. libnetservices was built from main f3139561f5, with and without this change, on x86_gcc2 hybrid (gcc 2.95.3, VM), x86 (gcc 15, same VM) and x86_64 (gcc 15, VM). Results, the same on all three builds: with main the request went out, and the server saw an injected `X-Injected: yes` header line. With this change the request ends with `B_BAD_VALUE` before connecting, and the server sees no connection at all.


Assisted-by: Claude Opus 5.5
