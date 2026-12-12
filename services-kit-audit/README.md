# BUrl and Services Kit audit (started 2026-12-12)

Scope: `src/kits/support/Url.cpp` (BUrl, in libbe), the legacy Services Kit
`src/kits/network/libnetservices` (static libnetservices.a), and
`src/kits/network/libnetservices2`. Read at RenkuOS origin/main a9dd97a717.
Every finding is also checked against upstream Haiku master 4e7196a021.

In-tree users of libnetservices.a: Package Kit (`FetchFileJob`, so pkgman
repository and package downloads), HaikuDepot, WebPositive (cookie window,
context), the http_streamer media plugin, and websearchfs. libnetservices2
has no in-tree users (tests only), so it comes second.

RenkuOS-only changes against Haiku in this area (from git): cookie domain and
storage hardening (8bad337c0f, 801ab49210), bounded chunk sizes (a0e949babc),
chunked framing before Content-Length (af9f7c296b), BUrl string regeneration
(3bd07d5efa), the request timeout fix (a7fec2e513), and libnetservices2
HttpParser hardening.

Status: code reading in progress. Nothing below is confirmed by a test yet.
Test harnesses run on VM 108/109 (book them in COORDINATION.md first).

## Files read in full

- Url.cpp
- libnetservices: HttpRequest.cpp, NetworkRequest.cpp, HttpHeaders.cpp,
  HttpAuthentication.cpp, NetworkCookie.cpp, NetworkCookieJar.cpp,
  UrlContext.cpp, DataRequest.cpp, FileRequest.cpp, UrlRequest.cpp

To do: GopherRequest, HttpForm, HttpTime, HttpResult, UrlResult,
Geolocation, the listener classes, UrlProtocolRoster,
UrlSynchronousRequest; all of libnetservices2.

## Findings by code reading (to be tested)

"Haiku" = the same code is in Haiku master.

### Likely security relevant

| # | Where | Finding | Haiku |
|---|---|---|---|
| S1 | NetworkCookieJar UrlIterator, HttpRequest::_SerializeHeaders | Cookies are chosen by domain list and path only. `BNetworkCookie::IsValidForUrl()` is never called anywhere, so the Secure flag is not checked (a Secure cookie goes out over http://), and host-only cookies are sent to every subdomain, because the iterator walks up the parent domains. RFC 6265 §5.4 steps 1 and the secure-only rule. | same |
| S2 | HttpRequest::_ProtocolLoop, 401 path | With SetUserName() set, every 401 sets `newRequest = true` and nothing counts the retries, so a server that always answers 401 makes the request loop forever. | same |
| S3 | HttpRequest::_ProtocolLoop / UrlContext | Credentials given with SetUserName/SetPassword are used for whatever host answers 401, including a host reached by a redirect, so Basic credentials can go to a different (redirect target) host in clear text. curl only sends them to the original host unless `--location-trusted`. | same |
| S4 | HttpRequest::_ProtocolLoop (fOptAutoReferer) | Referer is `fUrl.UrlString()`, which keeps `user:password@` and the `#fragment`. RFC 9110 §10.1.3: a client must not send userinfo or fragment in Referer. It is also sent from https to http. | same |
| S5 | HttpRequest::_ParseStatus | A status line of exactly 12 bytes (`HTTP/1.1 200`, no reason phrase) passes the `CountChars() < 12` check, then `CopyInto(text, 13, -1)` calls `SetTo(data + 13, -1)`, which runs strnlen past the string's terminator: heap over-read. | same |
| S6 | UrlContext::GetAuthentication | Credentials are keyed by host + path only: no scheme or port. Basic credentials entered for https://host/ are also sent to http://host/ and to other ports. RFC 7617 §2.2 protection space is scheme + host + port. | same |
| S7 | UrlContext::HasCertificateException | A certificate exception is matched by certificate only, not by host, so once a user accepts a self-signed certificate it is accepted for any host. | same |
| S8 | BNetworkCookie::_CanBeSetFromDomain | No public suffix list (existing FIXME): Domain=co.uk is accepted from any host ending in .co.uk. Substring domain matching on IP addresses (existing FIXME). | same |
| S9 | BNetworkCookie::ParseCookieString | A Secure cookie may be set from an http:// URL, and an http:// response may overwrite a Secure cookie (RFC 6265bis §5.7, "Leave Secure Cookies Alone"). | same |
| S10 | BUrl::SetAuthority | `http://a@b.com@c.com/` gives host `b.com` (the rest is dropped silently). Browsers (WHATWG URL) take the last `@`: host `c.com`. Parser difference, matters if anything checks BUrl::Host() against an allow list. | same |

### Bugs

| # | Where | Finding | Haiku |
|---|---|---|---|
| B1 | BUrl::_DoUrlEncodeChunk | `snprintf("%X", chunk[i])` with a signed char: bytes >= 0x80 encode as `%FFFF` (UTF-8 text is broken), bytes < 0x10 as one digit (`%A`). | same |
| B2 | BUrl::_IsProtocolValid | `int8 index`: a scheme longer than 127 characters wraps the index to -128 and reads before the string (IsValid() returns false, or reads out of bounds). | same |
| B3 | BUrl::SetUrlString(url, encode) | The result of `UrlEncode()` is thrown away, so `encode` (the default for `BUrl(const char*)`) does nothing. Probably keep the behaviour and fix the docs. | same |
| B4 | BUrl::SetAuthority | Port parsed with `atoi`, no range check: `:65616` becomes port 80 in BNetworkAddress (uint16), overflow is undefined. Trailing junk after the digits is ignored. | same |
| B5 | BUrl::IDNAToAscii/IDNAToUnicode | Only `err` is checked, not `IDNAInfo::hasErrors()`, so invalid labels pass. Uses UTS #46 transitional processing (flags 0): `faß.de` becomes `fass.de`; browsers use non-transitional. A NULL converter is not checked. | same |
| B6 | BHttpAuthentication::Base64Encode | Uses the base64url alphabet (`-_`) instead of RFC 4648 §4 (`+/`), so Basic credentials whose encoding contains 62/63 are wrong. `int8 remaining` breaks padding for strings over 127 bytes. | same |
| B7 | BHttpAuthentication Digest | cnonce = MD5(opaque), fixed and predictable (RFC 7616 §3.4: random). Without qop, `uri` is not sent and the response uses the qop form (RFC 2069 form needed). `uri` is the path without the query. | same |
| B8 | HttpRequest::_SendPostData | Multipart file upload calls `fListener->UploadProgress()` without a NULL check (crash with no listener) and passes the chunk size, not the total sent. | same |
| B9 | HttpRequest receive loop | A chunked response that ends (EOF) before the last 0-size chunk returns B_OK: truncated data is reported as success. curl reports "transfer closed with outstanding read data". | same |
| B10 | HttpRequest | `Transfer-Encoding` and `Content-Encoding` are compared case-sensitively and as a single value (`gzip, chunked` and `Chunked` are not recognised; RFC 9112 §6.1, case-insensitive). | same |
| B11 | HttpRequest | A whole chunk is buffered in memory before it is written out (twice: fInputBuffer and the temp buffer); headers have no size or count limit. A server can make the client allocate large amounts. | same (RenkuOS caps chunk size at SSIZE_MAX-2) |
| B12 | BNetworkCookie::IsValidForPath | The request path is cut back to its directory first, so a cookie with Path=/account is not sent to /account (RFC 6265 §5.1.4 path-match). | same |
| B13 | NetworkCookieJar::AddCookie | The replaced cookie is removed from the list but never deleted (leak per cookie update). No per-domain or total cookie limit. operator= leaks the old lists. | same |
| B14 | BFileRequest::_ProtocolLoop | For a node that is neither file nor directory (`file:///dev/null`, a FIFO) BDirectory fails, GetNextEntry() returns B_NO_INIT forever, and the loop writes entries without end, with an uninitialised `name` buffer. | same |
| B15 | BFileRequest | The URL path is not percent-decoded (`%20` paths fail). A read calls update_mime_info() on the file. | same |
| B16 | BDataRequest | Non-base64 data: URLs are not percent-decoded (RFC 2397). | same |
| B17 | BNetworkRequest::_ProtocolSetup | Installs an empty SIGUSR1 handler for the whole team, replacing the application's own handler (existing TODO). | same |

Minor, recorded only: `?` (empty query) is dropped when resolving a relative
reference; SetPath("x") on a URL with an authority gives `http://hostx`;
operator== takes a non-const reference; a header line without `:` is stored
with an empty name; Base64Decode does not reject invalid characters;
redirect `--maxRedirs > 0` allows 7, not 8; 308 is not followed; FileRequest
directory listing does not escape CR/LF/TAB in file names (EPLF);
UrlRequest sets fRunning = false before RequestCompleted() runs.

## Plan

1. Finish reading (list above), then libnetservices2.
2. Test programs on VM 108 and VM 109 (gcc2 and x86), against the installed
   stock libraries: a BUrl harness (B1-B5, S10), a local HTTP test server
   for HttpRequest (S2-S5, B8-B11), cookie jar tests (S1, S9, B12, B13),
   BFileRequest on /dev/null (B14).
3. Check HaikuWebKit's use of BNetworkCookieJar (WebPositive) for S1.
4. Proposed fixes, lowest risk first, after the results.
