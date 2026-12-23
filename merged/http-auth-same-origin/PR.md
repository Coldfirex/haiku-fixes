The user name and password given with `BHttpRequest::SetUserName()` and `SetPassword()` are used for whatever server answers 401, including a server the request was redirected to. For example, a redirect from http://a.example/ to http://b.example/ that answers 401 gets the credentials, in clear text for Basic authentication.

This change uses them only while the request is on the origin it was made for (scheme, host and port, RFC 6454 section 4). After a redirect to another origin they are no longer sent. A redirect back to the same origin keeps them.

Credentials stored in the `BUrlContext` are still used, for the origin they were stored for: since #1319 (merged 2026-12-16) the context keeps them per scheme, host and port. Both changes are needed. Without #1319, a redirect that changes only the scheme or the port would find the first origin's entry in the context and send it.

curl does the same: "curl only sends its credentials to the initial host" when following redirects, unless told otherwise with `--location-trusted`. Since 7.83.0 (CVE-2022-27776), the same-host check also compares port and protocol.

Haiku has the same code.

## Revert plan

One commit in src/kits/network/libnetservices (HttpRequest.cpp, and the private header headers/private/netservices/HttpRequest.h): `git revert` it. Nothing else depends on it.

## How this was tested

A test program (`sktest`) runs a small HTTP and HTTPS server on the loopback interface in the same team. libnetservices was built from main b17c89f461, with and without this change, on x86_gcc2 hybrid (gcc 2.95.3, VM), x86 (gcc 15, same VM) and x86_64 (gcc 15, VM). Every request has `SetUserName()`/`SetPassword()`, and every server asks for credentials with a 401. The results are the same on all three builds:

| redirect | credentials sent to the new URL, main | with this change |
|---|---|---|
| other host (127.0.0.1 to `localhost`, same port) | yes | no |
| other port only | yes | no |
| other scheme only (https to http, same host and port) | yes, in clear text | no |
| same origin, other path | yes | yes, the request ends with status 200 |

In the port and scheme tests the first origin asks for and gets the credentials before it redirects, so they are in the context by then. The path is the same on both origins.

A test of the context alone (credentials stored for another scheme, another port, and the same origin) sends only those of the same origin, with and without this change.

The rest of the same suite was run before and after on all three builds: 32 runs each (URL parsing, cookies, auth, redirects, chunked, upload, 404 handling, file URLs), 3 of them under the guarded heap. Apart from the redirect to another host, the output differed only in ports and addresses.

## Known limits

A redirect replaces the URL of the request object. If a program runs the same object a second time, the request starts from the redirected URL, and the credentials count for that origin. Nothing in the tree does this.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
