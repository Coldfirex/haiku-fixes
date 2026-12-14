# libnetservices: keep request credentials to the URL's origin

The user name and password given with `BHttpRequest::SetUserName()` and `SetPassword()` are used for whatever server answers 401, including a server the request was redirected to. For example, a redirect from http://a.example/ to http://b.example/ that answers 401 gets the credentials, in clear text for Basic authentication.

This change uses them only while the request is on the origin it was made for (scheme, host and port, RFC 6454 section 4). After a redirect to another origin they are no longer sent. A redirect back to the same origin keeps them. Credentials stored in the `BUrlContext` for the new origin are still used.

curl does the same: "curl only sends its credentials to the initial host" when following redirects, unless told otherwise with `--location-trusted`. Since 7.83.0 (CVE-2022-27776), the same-host check also compares port and protocol.

Haiku has the same code.

## Revert plan

One commit in src/kits/network/libnetservices (HttpRequest.cpp, and the private header headers/private/netservices/HttpRequest.h): `git revert` it. Nothing else depends on it.

## How this was tested

A test program (`sktest`) runs a small HTTP server on 127.0.0.1 in the same team. libnetservices was built from main 746c76fe80 (which has #1293 and #1294), with and without this change, on x86_gcc2 hybrid (gcc 2.95.3, VM), x86 (gcc 15, same VM) and x86_64 (gcc 15, VM). Every build also had #1303 (not merged yet). Without it the uninitialized stop-on-error option can end the request at the first 401, before the redirect is followed. That happened in both the stock and the patched 32-bit builds today.

- `credredirect`: a request with `SetUserName()`/`SetPassword()` to 127.0.0.1, redirected to `localhost` on the same port (another host), which answers 401. Without this change, the 401 from `localhost` was answered with a third request that sent `Authorization: Basic` with `origuser:origpass` to `localhost`. With it there are only the two requests, and the credentials never go to the other host. Same on all three builds.

- `credsame`: the same, but redirected to another path on the same origin. Same with and without this change: the credentials still go to `/b` on the same origin, and the request ends with status 200.

The rest of the same suite was run before and after on all three builds: 29 other tests (URL parsing, cookies, auth, redirects, chunked, upload, 404 handling, file URLs), 3 of them under the guarded heap. Apart from `credredirect`, the output differed only in ports, addresses and process IDs.

Assisted-by: Claude Opus 5.5
