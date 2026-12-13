# libnetservices2: refuse a URL that would split the request

Two commits.

**Refuse a URL that would split the request.** `BHttpRequest` writes the URL's host, path and query into the request line and the `Host` field as they are. Parsing a URL string refuses spaces, tabs, CR and LF, but `BUrl::SetHost()`, `SetPath()` and `SetRequest()` accept anything. An application that builds a URL from untrusted parts can therefore add header lines, or a whole second request, to what is sent. `SetUrl()`, and with it the constructor and each redirect, now throws `BInvalidUrl` when the host, path or query holds a space or a control character. RFC 9112 section 3 allows neither in a request line. The documentation says so.

**Fail a redirect that cannot be followed.** To follow a redirect, the session's data thread builds the new request inside its `catch (const Redirect&)` handler. That calls `SetUrl()`, which throws for a URL it does not take: a redirect to `ftp:` (`BUnsupportedProtocol`), or, with the first commit, one with a control character in it. An exception thrown in a handler is not caught by the other handlers of the same `try`, so it left the data thread. On main, the test program was ended by `std::terminate()` ("terminate called after throwing an instance of 'BPrivate::Network::BUnsupportedProtocol'")
. This commit catches it there and fails that request with the exception.

Haiku has the same code. The legacy kit has the same problem; a separate PR fixes it there.

## Revert plan

Two commits in src/kits/network/libnetservices2 (HttpRequest.cpp, HttpSession.cpp) and docs/user/netservices/HttpRequest.dox: `git revert` both. The second commit can stay on its own; the first should not be kept without the second.

## How this was tested

A test program (`nstest`) runs a small HTTP server on 127.0.0.1 in the same team. libnetservices2 was built from main f3139561f5, with and without these commits, on x86 (gcc 15, the x86_gcc2 hybrid VM) and x86_64 (gcc 15, VM).

- `urlsplit`: the path `/a HTTP/1.1\r\nX-Injected: yes\r\nX-Pad: /a` set with `SetPath()`. With main the request was sent and the server saw the injected `X-Injected: yes` line. With these commits the URL is refused with `BInvalidUrl`, and nothing is sent. Same on both builds.

- `redirftp`: a redirect to `ftp://127.0.0.1/x`, then a second request in the same session. With main the program was aborted, as described above. With these commits the redirected request fails with "Unsupported Protocol", and the second request completes with status 200. Same on both builds.

- `redirctl`: a redirect to `/b\001c`, then a second request. The same with and without these commits: the `Location` field with the control character is already refused when the response fields are parsed, so the request fails before any redirect, and the second request completes with status 200. So this case never reaches the new code.


The in-tree libnetservices2 tests: The in-tree libnetservices2 tests (ExclusiveBorrowTest, HttpProtocolTest and HttpTest: 10 tests) all pass on both builds, on a tree with every libnetservices2 fix from this audit and #1276, which they need to compile. They also all pass on main with #1276.


Assisted-by: Claude Opus 5.5
