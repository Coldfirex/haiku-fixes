# libnetservices: do not send a URL that would split the request

`BHttpRequest` writes the URL's host, path and query into the request line and the `Host` field as they are. Parsing a URL string refuses spaces, tabs, CR and LF, but `BUrl::SetHost()`, `SetPath()` and `SetRequest()` accept anything. An application that builds a URL from untrusted parts can therefore add header lines, or a whole second request, to what is sent. Through a proxy, the host is not even resolved first, and the scheme (`BUrl::SetProtocol()`) goes into the request line too.

This change fails the request with `B_BAD_VALUE` when the host, path, query or scheme holds
 a space or a control character. RFC 9112 section 3 allows neither in a request line. The check runs for every request in the redirect loop, so redirect targets are checked too. Raw bytes of 0x80 and above still pass, as before.

Haiku has the same code. libnetservices2 has the same problem; a separate PR fixes it there.

## Revert plan

One commit in src/kits/network/libnetservices/HttpRequest.cpp: `git revert` it. Nothing depends on it.

## How this was tested

A test program (`sktest urlsplit`) runs a small HTTP server on 127.0.0.1 in the same team. It sets the path `/a HTTP/1.1\r\nX-Injected: yes\r\nX-Pad: /a` with `SetPath()`, makes the request, and prints what the server received. libnetservices was built from main f3139561f5, with and without this change, on x86_gcc2 hybrid (gcc 2.95.3, VM), x86 (gcc 15, same VM) and x86_64 (gcc 15, VM). Results, the same on all three builds: with main the request went out, and the server saw an injected `X-Injected: yes` header line. With this change the request ends with `B_BAD_VALUE` before connecting, and the server sees no connection at all.


**After review**, retested with `sktest urlsplit` against a local server that logs the requests it receives. Same results on x86_gcc2 and x86 (VM 109) and x86_64 (VM 108):

| URL | main | with the change |
|---|---|---|
| path with CR LF, set with `SetPath()` | sent, the server sees an extra `X-Injected: yes` field | `B_BAD_VALUE`, nothing sent |
| scheme `http\r\nX-Injected: yes\r\nX-Pad: http`, through a proxy | sent, the proxy sees `X-Injected: yes` | `B_BAD_VALUE`, nothing sent |

Assisted-by: Claude Opus 5.5

