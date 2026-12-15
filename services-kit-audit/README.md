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

Status: code reading done. 16 legacy-kit findings confirmed by test on
VM 109 (x86 with gcc 15, and gcc2) and VM 108 (x86_64), same results on all three except B36 (results-x86.txt,
results-gcc2.txt, results-x86_64.txt). The
six libnetservices2 findings are confirmed on x86 and x86_64 too (below).

## Confirmed by test

Test program `sktest.cpp` (built by `build.sh`, run by `run.sh`): it
compiles libnetservices from RenkuOS main a9dd97a717 together with the
tests, and has its own HTTP server on 127.0.0.1 that logs what the client
sends. devnull, upload and status12 were also run against the installed
stock `libnetservices.a`, with the same result. Output: `results-x86.txt`.

| # | Test | Result (VM 109, x86) |
|---|---|---|
| B1 | urlenc | `UrlEncode("a\xc3\xa9\n")` = `a%FFFF%FFFF%A` (expected `a%C3%A9%0A`) |
| B2 | longproto | scheme of 100 chars valid; 200 and 300 chars: IsValid() false |
| S10, B4 | authat | `http://a@b.example@c.example/` → host `b.example`; port 65616 accepted; `:80abc` → 80; `:99999999999` → 2147483647; all IsValid() |
| B6 | b64 | `~~~` → `fn5-` (expected `fn5+`), `u:\xfb\xff` → `dTr7_w==` (expected `dTr7/w==`); 257 bytes: first `=` at 2 instead of 343 |
| S1 | cookies, securecookie | host-only cookie from example.com returned for sub.example.com; Secure cookies returned for http://; on the wire, `Cookie: sec=1` (Secure) sent over http:// |
| S9 | cookies, securecookie | `Secure` cookie set from an http:// response is stored and sent back |
| B12 | cookies | `p=1; Path=/account` not returned for /account, returned for /account/x |
| B13 | cookieleak | 20000 replacements of one cookie: +4.7 MiB each round (~240 bytes per replacement), jar holds 1 cookie |
| S5 | status12 | status line `HTTP/1.1 200`: status text is 2 bytes of heap garbage (`ng`); under the guarded heap the read hits the guard page after a 21-byte allocation and the team crashes |
| S2 | loop401 | SetUserName + a server that always answers 401: 3942 requests in 5 s, still running until stopped |
| S4 | referer | after a redirect: `Referer: http://user:secret@127.0.0.1:PORT/a#frag` |
| S3 | credredirect | credentials set for 127.0.0.1, redirect to localhost, which answers 401: client sends `Authorization: Basic b3JpZ3VzZXI6b3JpZ3Bhc3M=` (origuser:origpass) to localhost |
| B9 | chunktrunc | chunked response without the final 0 chunk: request B_OK, 5 bytes |
| B14 | devnull | `file:///dev/null`: `assert(node.IsDirectory())` fires and aborts the application; the stock release library has asserts enabled too, so the code-read "infinite loop" is in practice an abort |
| B8 | upload, uploadlistener | multipart file upload with no listener crashes; the same upload with a listener succeeds |

x86_64 (VM 108, `results-x86_64.txt`): every result above is the same,
except loop401 and credredirect. There the request stops with
B_INTERRUPTED right after the 401 status line, because of B36 below. The
status12 text is empty instead of garbage there; the guarded-heap run
still crashes on the over-read.

| # | Where | Finding (found by the x86_64 run) | Haiku |
|---|---|---|---|
| B36 | BHttpRequest constructors / _ResetOptions | `fOptStopOnError` (a 1-bit field) is never initialised, so it holds whatever the heap had. When it reads as set, every response with status >= 400 sets fQuit, drops the body and returns B_INTERRUPTED instead of the result (a 404 is not reported as B_RESOURCE_NOT_FOUND). It changes between builds and runs: set on VM 108 x86_64 (every time, 3/3 runs), clear on VM 109. The debug listener shows the request ending right after "Status line received: Code 401". Affects every in-tree caller that doesn't call SetStopOnError() (Package Kit FetchFileJob, HaikuDepot, websearchfs). One-line fix: initialise it to false in _ResetOptions. | same (since 78b1442051) |

libnetservices2 (`nstest.cpp`, built by `build-ns2.sh` with gnu++17, so x86
and x86_64 only; output `results-ns2-x86.txt` and `results-ns2-x86_64.txt`;
every result is the same on VM 108 x86_64):

| # | Test | Result (VM 109, x86) |
|---|---|---|
| S12 | redirloop | /a → /b → /a with SetMaxRedirections(3): 3920 requests in 5 s, never completes |
| B18 | shortbody | 10-byte body declared as 100: the `http:data` thread uses 999 ms CPU per second; a second request in the same session is never sent (server saw 1 connection) |
| B19 | longheader | one 9000-byte header line: "Response did not include a complete header section" |
| B20 | emptyvalue | `X-Empty:` header: "Invalid format or unsupported characters in input" |
| B21 | early103 | a 103 Early Hints before the 200: result is status 103, and the whole 200 response becomes the body |
| B22 | semleak | 200 completed requests: 7 → 207 semaphores |
| S13 | authredirect | SetAuthentication(origuser, origpass), 302 from 127.0.0.1 to localhost: `Authorization: Basic b3JpZ3VzZXI6b3JpZ3Bhc3M=` sent to both hosts |
| B27 | b64auth | user `u`, password `\xfb\xff`: `Authorization: Basic dTr7_w==` (RFC 4648 §4: `dTr7/w==`) |
| B26 | movefield | after `b = std::move(a)`: name `X-Test`, value empty (move construction keeps the value) |
| B25 | stall | server sends headers and 2 of 10 body bytes, then stops; SetTimeout(2 s): still not completed after 15 s |
| B19 | longurl | request side: a 9000-byte path fails with "No capacity left in buffer to append data" (curl and browsers send URLs well past 8 KiB) |
| B28 | bigzip | gzip body streamed to a BDataIO target (not memory): 63 MiB decompressed OK; 65 and 70 MiB fail with "Decompressed HTTP response body exceeds the maximum supported size" after 64 MiB is written. RenkuOS-only regression |
| B35 | locale | `Sun, 06 Nov 1994 08:49:37 GMT` parses under the C locale; after `setlocale(LC_ALL, "de_DE.UTF-8")` or `fr_FR.UTF-8` parse_http_time() throws "does not match the expected format" (the legacy BHttpTime switches to POSIX first and is not affected) |

Not tested: B23 (cancel/new-request race in one round) and B24 (an
uncaught throw in the session threads needs a socket or wait failure).

Build note: RenkuOS main lacks Haiku 3aaa0b4fa4 ("libnetservices2: missing
type in HttpSerializer.h", adds `#include <sys/types.h>`); with gcc 15 the
file does not compile outside the jam build. build-ns2.sh works around it
with `-include sys/types.h`. Cherry-pick candidate.

Test harness notes: `MALLOC_DEBUG=g` must be set inside `setarch x86`
(`setarch x86 env LD_PRELOAD=...`), otherwise setarch itself crashes under
the guarded heap and debug_server holds it.

## Files read in full

- Url.cpp
- libnetservices: HttpRequest.cpp, NetworkRequest.cpp, HttpHeaders.cpp,
  HttpAuthentication.cpp, NetworkCookie.cpp, NetworkCookieJar.cpp,
  UrlContext.cpp, DataRequest.cpp, FileRequest.cpp, UrlRequest.cpp

- Part 2 (read by a background agent, same rules): GopherRequest, HttpForm,
  HttpTime, HttpResult, UrlResult, Geolocation, the listener classes,
  UrlProtocolRoster, UrlSynchronousRequest; all of libnetservices2; callers.

## Findings by code reading (see the table above for test results)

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
| B6 | BHttpAuthentication::Base64Encode | Uses the base64url alphabet (`-_`) instead of RFC 4648 §4 (`+/`), so Basic credentials whose encoding contains 62/63 are wrong. `int8 remaining` puts padding in the middle for input of 257 bytes or more when the length left is 1 or 2 more than a multiple of 256 (tested: round trip fails from 257 bytes). | same |
| B7 | BHttpAuthentication Digest | cnonce = MD5(opaque), fixed and predictable (RFC 7616 §3.4: random). Without qop, `uri` is not sent and the response uses the qop form (RFC 2069 form needed). `uri` is the path without the query. | same |
| B8 | HttpRequest::_SendPostData | Multipart file upload calls `fListener->UploadProgress()` without a NULL check (crash with no listener) and passes the chunk size, not the total sent. | same |
| B9 | HttpRequest receive loop | A chunked response that ends (EOF) before the last 0-size chunk returns B_OK: truncated data is reported as success. curl reports "transfer closed with outstanding read data". | same |
| B10 | HttpRequest | `Transfer-Encoding` and `Content-Encoding` are compared case-sensitively and as a single value (`gzip, chunked` and `Chunked` are not recognised; RFC 9112 §6.1, case-insensitive). | same |
| B11 | HttpRequest | A whole chunk is buffered in memory before it is written out (twice: fInputBuffer and the temp buffer); headers have no size or count limit. A server can make the client allocate large amounts. | same (RenkuOS caps chunk size at SSIZE_MAX-2) |
| B12 | BNetworkCookie::IsValidForPath | The request path is cut back to its directory first, so a cookie with Path=/account is not sent to /account (RFC 6265 §5.1.4 path-match). | same |
| B13 | NetworkCookieJar::AddCookie | The replaced cookie is removed from the list but never deleted (leak per cookie update). No per-domain or total cookie limit. operator= leaks the old lists. | same |
| B14 | BFileRequest::_ProtocolLoop | **Tested: assert(node.IsDirectory()) aborts the application (asserts are on in release builds).** By code: for a node that is neither file nor directory (`file:///dev/null`, a FIFO) BDirectory fails, GetNextEntry() returns B_NO_INIT forever, and the loop writes entries without end, with an uninitialised `name` buffer. | same |
| B15 | BFileRequest | The URL path is not percent-decoded (`%20` paths fail). A read calls update_mime_info() on the file. | same |

B15 and B3 need a decision together (not fixed): 1d242620b4 also removed
FileRequest's UrlDecode, expecting BUrl to hold encoded URLs, but BUrl's
`encode` flag does nothing (B3), so BUrl(BPath) keeps the raw path. Decoding
in BFileRequest alone would break files named like `100%41.txt` opened through
BUrl(BPath); making `encode` work would double-encode every caller that
already passes an encoded string with the default `encode = true`.
| B16 | BDataRequest | data: URLs are not percent-decoded (RFC 2397), base64 or not. Decoding was removed by 1d242620b4 (2019); DataTest SimpleTest/UrlDecodeTest then failed and were disabled (63ad603268). | same |
| B17 | BNetworkRequest::_ProtocolSetup | Installs an empty SIGUSR1 handler for the whole team, replacing the application's own handler (existing TODO). | same |

Minor, recorded only: `?` (empty query) is dropped when resolving a relative
reference; SetPath("x") on a URL with an authority gives `http://hostx`;
operator== takes a non-const reference; a header line without `:` is stored
with an empty name; Base64Decode does not reject invalid characters;
redirect `--maxRedirs > 0` allows 7, not 8; 308 is not followed; FileRequest
directory listing does not escape CR/LF/TAB in file names (EPLF);
UrlRequest sets fRunning = false before RequestCompleted() runs.

## Code read, part 2 (S11-S16, B18-B35)

### Part 2: likely security relevant

| # | Where | Finding | Haiku |
|---|---|---|---|
| S11 | GopherRequest::_ParseInput | Gopher menus are turned into HTML, and `_HTMLEscapeString` escapes only `& < >`, not `"`, so a selector or host breaks out of `href="..."` (attribute injection). Worse, the `h` item's `URL:` link and the telnet/tn3270/cso links are built *after* escaping, so they go in raw: `URL:javascript:...` or `"><script>` from a gopher server lands in the page as is. Only matters if a browser renders BGopherRequest output (no in-tree user; HaikuWebKit to check). | same |
| S12 | libnetservices2 HttpSession::Request(Request&, Redirect) | `fRemainingRedirects = original.fRemainingRedirects--;` is a post-decrement: the new request gets the old count, and the decrement goes to the dying original. The redirect limit never counts down, so A→B→A redirects loop forever. | same |
| S13 | libnetservices2 HttpRequest::SerializeHeaderTo + redirect | The Basic `Authorization` header (SetAuthentication) and all optional fields are re-sent after every redirect, to any host and from https to http. curl drops credentials on a cross-host redirect; RFC 9110 §15.4 leaves it to the client, and browsers strip `Authorization` cross-origin. Same class as S3. | same |
| S14 | libnetservices UrlProtocolAsynchronousListener::MessageReceived | The dispatching listener stores the IP as `"url:hostIp"`, but the asynchronous listener reads `"url:ip"`. FindString fails and `HostnameResolved(caller, ip)` gets an uninitialised `const char*`: a crash, or a garbage read, in any subclass that uses the argument. No in-tree users. | same |
| S15 | HttpForm::_GetMultipartHeader | Field names and file names go into `Content-Disposition: ...name="..."; filename="..."` without escaping `"`, CR or LF (a BFS file name can contain them). That lets the multipart part headers be injected. RFC 7578 §4.2 requires escaping/percent-encoding. The boundary is 16 digits from `srand(time(NULL))`, so it is predictable (RFC 2046 §5.1.1), and it reseeds the application's own rand(). | same |
| S16 | Both kits: BUrl setters → request line | `SerializeHeaderTo` / `_SerializeRequest` write `Url().Path()` and `Request()` unchanged. BUrl only rejects CR/LF/space when it *parses* a string; `SetPath()`/`SetRequest()`/`SetHost()` accept anything, so an app that builds a BUrl from untrusted parts can inject CRLF into the request line or Host header (request splitting). BUrl::IsValid() does not check these characters. | same |

### Part 2: bugs

| # | Where | Finding | Haiku |
|---|---|---|---|
| B18 | libnetservices2 HttpSerializer::Serialize | If the request body BDataIO hits EOF before the declared size, `ReadFrom` returns 0, nothing changes state, and the `while (!finishing)` loop spins forever in the session's single data thread, so every request in that BHttpSession stalls. | same |
| B19 | libnetservices2 HttpBuffer (8 KiB fixed) + HttpSession | `kMaxHeaderLineSize` (64 KiB) is defined but never used. The receive buffer has a fixed 8 KiB capacity. If one status or header line is longer than the free space, `ReadFrom` calls `Read(ptr, 0)`; that returns 0 and is treated as EOF, so the response fails with "incomplete header section". Long CSP or Set-Cookie lines are real. The request side throws if the serialized request headers exceed 8 KiB (long URLs). | same |
| B20 | libnetservices2 HttpFields `validate_value_string` | An empty field value (`X-Foo:`) or a value with an HTAB inside throws InvalidInput, which fails the whole response. RFC 9110 §5.5 allows both. | same |
| B21 | libnetservices2 HttpParser | 1xx responses (100 Continue, 103 Early Hints) are treated as the final response (existing TODO). With 103 and no Content-Length, the real response becomes the body. RFC 9110 §15.2: a client must accept 1xx responses before the final one. | same |
| B22 | libnetservices2 HttpResultPrivate | `data_wait = create_sem(...)` is never deleted (there is no destructor), so each request leaks one kernel semaphore for the life of the team. | same |
| B23 | libnetservices2 HttpSession DataThreadFunc, Cancel | Cancel finds the object_wait_info slot by walking `connectionMap` (ordered by fd), but the new requests in that round were `push_back`ed in arrival order. If a cancel and a new request arrive in the same round, the wrong request can be cancelled. | same |
| B24 | libnetservices2 HttpSession threads | `throw BRuntimeError/BSystemError` from ControlThreadFunc/DataThreadFunc (for example "Socket was deleted", "Invalid state", or wait_for_objects failing) is not caught, so std::terminate aborts the whole application. | same |
| B25 | libnetservices2 HttpSession | After the connection is set non-blocking there is no read timeout (SetTimeout only covers connect), so a server that stalls holds the request forever. Connect is blocking in the single control thread, so one slow host delays every new request. | same |
| B26 | libnetservices2 HttpFields::Field move assignment | `fValue = std::move(other.fValue); fValue = std::string_view();` clears its *own* value: after a move-assign, Value() is empty (and `other.fValue` keeps its view). | same |
| B27 | NetServicesMisc encode_to_base64 | Same base64url alphabet and `int8 remaining` bug as B6, so libnetservices2 Basic auth is also wrong for some credentials. | same |
| B28 | libnetservices2 HttpBodyDecompression (RenkuOS-only) | The new 64 MiB `kMaximumDecompressedBodySize` cap fails any legitimate gzip response that inflates beyond 64 MiB. That is a regression risk for large compressed downloads; it should probably apply only when the body goes to memory (no bodyTarget). | RenkuOS-only |
| B29 | HttpForm::_ExtractNameValuePair | `int16` indexes: a form string over 32767 bytes wraps the `&`/`=` positions negative, giving bad CopyInto offsets, and `*index = firstAmpersand + 1` can go backwards (infinite loop). Repeated field names are dropped (std::map). | same |
| B30 | HttpTime (legacy) ToString | The `B_HTTP_TIME_FORMAT_*` enum does not match the 8-entry `kDateFormats` table. RFC1123 (0) prints without "GMT" (RFC 9110 §5.6.7 IMF-fixdate requires it); RFC1036 (2) prints the no-timezone RFC850 form; ASCTIME (3) prints RFC850. HaikuDepot sends `If-Modified-Since` with FORMAT_COOKIE (1), which is correct. | same |
| B31 | Cookie expiry via BDateTime | `BDateTime::Time_t()` uses mktime (local time) but `SetTime_t()` is plain UTC arithmetic, so `BNetworkCookie::ExpirationDate()` is off by the UTC offset. The netscape-format Flatten/Unflatten in NetworkCookieJar shifts each cookie by the offset on every save/load. (Expiry checks themselves compare UTC fields with UTC fields and are fine.) Also `BDateTime::operator!=` uses `&&` (libbe, outside scope). | same |
| B32 | GopherRequest::_ParseInput footer | The footer write is guarded by `fListener != NULL` but writes to `fOutput`: a NULL `fOutput` with a listener crashes; with no listener the footer is never written. The movie item closes with `</audio>`. | same |
| B33 | Geolocation | The helper listener locks the mutex in ConnectionOpened and unlocks it in RequestCompleted. A failed connect means an unlock without a lock (UB); a redirect or 401 retry calls ConnectionOpened twice, a relock on the same thread (deadlock). `BJson::Parse` reads the reply buffer as a C string without a terminator (heap over-read). Country() does `length -= 2` without a check. The User-Agent names Haiku and its mailing list. No in-tree callers. | same |
| B34 | UrlSynchronousRequest | Every callback prints to stdout unconditionally (`#define PRINT(x) printf x`). WaitUntilCompletion busy-waits on a non-atomic bool. No in-tree callers. | same |
| B35 | libnetservices2 HttpTime::_Parse | strptime runs in the current locale (the legacy class switches to POSIX first), so `%a`/`%b` may fail under non-English locales. Only used by API callers. | same |
| B40 | BUrlContext::GetAuthentication | The lookup cuts the path back with `Truncate(FindLast('/'))`, which drops the slash too: `host/dir/x` -> `host/dir` -> `host` -> `""`. An authentication stored for a directory (`http://host/dir/`, or the root `http://host/`) is never found for paths below it (but one stored for `/dir/page` is found for `/dir/page` and `/dir/page/x`). RFC 7617 2.2 puts every path at or below the directory in the same protection space. Effect: preemptive credentials are not sent there; the server answers 401 and the request authenticates again (one more round trip, not a leak). Found while testing S6; S6 keeps the same lookup. | same (checked 2026-12-12) |
| B41 | libnetservices2 HttpSession DataThreadFunc | The redirected request is built inside `catch (const Redirect&)`; its constructor calls BHttpRequest::SetUrl(), which throws for a URL it does not take (BUnsupportedProtocol for `Location: ftp://...`). An exception thrown in a handler is not caught by the sibling `catch (...)`, so it leaves the data thread (by code: std::terminate; nstest redirftp to confirm). Found while fixing S16; fixed in the same branch. | same |
| B42 | HttpForm::_GetMultipartHeader | A file's type is read with `BNodeInfo::GetType(tempMime)` into `char tempMime[128]`, but GetType() writes up to B_MIME_TYPE_LENGTH (241) bytes, so a BEOS:TYPE attribute of 129-241 bytes overflows the stack (by up to 113 bytes). GetType() does not validate the string either, so CR/LF in the attribute lands in the part header. Found while fixing S15; fixed in the same commit. sktest formescape (200-byte type) to confirm. | same |

Minor, recorded only: Gopher `new char[bytesRead]` then `RemoveData(Size())`
relies on both being equal; the GopherRequest socket is created in the
constructor and reused; the dispatching listener's BytesWritten is an int32;
HttpSession B_EVENT_DISCONNECTED does not release the control semaphore;
GetHost() uses port 0 for both http and https; HttpParser recognises
Content-Encoding case-sensitively; a chunked response with Content-Length
is accepted (RFC 9112 §6.3 says it ought to be treated as an error).

Checked, not bugs: the RenkuOS HttpParser hardening (status line,
Content-Length, chunk-size, single `chunked` Transfer-Encoding) looks
correct. Libnetservices2 truncated chunked/fixed bodies are reported
("Unexpected end of data"), unlike legacy B9. Reserved request field names
are compared case-insensitively (no `host:` bypass). HttpResult::Length
rejects signs and junk.

## Impact on in-tree callers

In-tree request senders all use the legacy kit (libnetservices.a); nothing
in-tree uses libnetservices2, BHttpForm, Gopher, Geolocation, the
asynchronous/dispatching listeners or BUrlSynchronousRequest.

- **Package Kit FetchFileJob** (pkgman, SoftwareUpdater, HaikuDepot
  installs): `MakeRequest` with the default context (gDefaultContext), a
  listener, `SetTimeout`, `SetRangeStart` for resume, and redirects on (8).
  No credentials. Affected: B9 (a truncated chunked download is reported as
  success; checksum checks, where the repo provides them, are the backstop),
  B10, B11, S5 (status-line over-read from a malicious or MITM server; with
  http repos that is anyone on the path), redirect https→http downgrade
  allowed, and S1 (cookies from any server share gDefaultContext in the
  process).
- **HaikuDepot**: `WebAppInterface::_SendJsonRequest` uses its own
  BUrlContext per request and adds a **Bearer token** with
  `context.AddAuthentication(url, ...)`, following redirects by default.
  S6 applies: the token is keyed by host+path with no scheme or port, so a
  redirect to `http://` on the same host and path prefix sends the token in
  clear text. A cross-host redirect does not get the token (the lookup is by
  host). `AbstractServerProcess::DownloadToLocalFile` sets
  `SetMaxRedirections(0)` and follows Location itself (301/302/303 only),
  re-using the default context. B30 does not apply (it uses FORMAT_COOKIE).
- **http_streamer (MediaPlayer etc. on http URLs)**: default context, the
  listener is also the output, `SetStopOnError(true)`. A malicious media
  server reaches S5, B9, B10 and B11 (a large chunk is buffered whole).
- **websearchfs**: `MakeRequest(url, &output, NULL)`, no listener, default
  context; S5/B9-B11 reachable from the search server.
- **WebPositive**: page loads go through HaikuWebKit's curl backend with its
  own cookie file (`CURL_COOKIE_JAR_PATH`). BNetworkCookieJar is only used
  for the BUrlContext, the archived "Cookies" setting and CookieWindow. So
  S1/S8/S9/B12 do not affect WebPositive: haikuwebkit 1.10.0 (the installed
  package) is built with `USE_CURL ON` (OptionsHaiku.cmake:241), links
  libcurl.so.4 and has no BNetworkCookieJar use (checked 2026-12-12 on VM
  108). Its BNetworkCookieJar backend (NetworkStorageSessionHaiku.cpp) is
  only built with USE_CURL off. B13 (leak) and B31 (expiry
  shift) affect the saved archive only if the netscape Flatten path is used
  (it uses Archive, so B31 does not apply there).
- S2/S3 (the 401 loop and credentials sent to a redirect target) need
  `SetUserName()`: no in-tree caller sets it, so it is API exposure only
  (third-party apps).
- B1 (UTF-8 percent-encoding) reaches in-tree code only through
  `BHttpForm::RawData()` (no in-tree users); B14 (`file:///dev/null` loop)
  through any MakeRequest caller given a user-supplied file: URL.

## Most important from part 2

1. S12: the libnetservices2 redirect limit never decrements, so redirect
   loops are endless (a one-character fix, also in Haiku).
2. B18: a short request body spins the libnetservices2 data thread forever.
3. S11: gopher listings are not escaped (`"` and raw `URL:` links), so a
   gopher server can inject script, if anything renders them.
4. S14: async listener HostnameResolved gets an uninitialised pointer
   (`url:ip` vs `url:hostIp`).
5. S13/S6 in practice: HaikuDepot's Bearer token can go out over http on a
   same-host https→http redirect; libnetservices2 re-sends Authorization on
   any redirect.
6. B19/B20/B21: libnetservices2 fails on header lines over 8 KiB, on empty
   header values, and on 1xx interim responses.
7. B22: one leaked semaphore per libnetservices2 request.

## Plan

1. Finish reading (list above), then libnetservices2.
2. Test programs on VM 108 and VM 109 (gcc2 and x86), against the installed
   stock libraries: a BUrl harness (B1-B5, S10), a local HTTP test server
   for HttpRequest (S2-S5, B8-B11), cookie jar tests (S1, S9, B12, B13),
   BFileRequest on /dev/null (B14).
3. Check HaikuWebKit's use of BNetworkCookieJar (WebPositive) for S1.
4. Proposed fixes, lowest risk first, after the results.

## Fixes (2026-12-12)

Order agreed with the user: B36, the 3aaa0b4fa4 cherry-pick, the small
libnetservices2 fixes, then B1/B6/B27 encoding, legacy HttpRequest (S5, B8,
S2, S4, B9), B14, cookies (S1, S9, B12, B13), credential scoping (S3, S6,
S13), the libnetservices2 parser (B18-B21), then the rest.

| Finding | hf folder | Branch (Coldfirex/Source) | State |
|---|---|---|---|
| B36 | submitted/http-stop-on-error-init | http-stop-on-error-init | PR #1303 |
| build (3aaa0b4fa4) | submitted/libnetservices2-serializer-types | libnetservices2-serializer-types | PR #1304 |
| S12 (+ int8 limit, below) | merged/libnetservices2-redirect-limit | libnetservices2-redirect-limit | PR #1305 (merged) |
| B22 | merged/libnetservices2-result-sem | libnetservices2-result-sem | PR #1306 (merged) |
| B26 | submitted/libnetservices2-field-move | libnetservices2-field-move | PR #1307 (unit test compiles; add-on not runnable, B38) |
| B38 | submitted/netservices2-test-build | netservices2-test-build | PR #1276 (compile-checked; tests not run) |

Found while fixing S12: `fRemainingRedirects` was an `int8`, so a
SetMaxRedirections() limit of 128-255 was negative and no redirect was
followed at all (nstest redironce: limits 128, 200, 255 return the 302).
Fixed in the same commit (uint8). Haiku has the same.

Test harness: build.sh and build-ns2.sh take `FIX=<dir>` to build with fixed
sources laid over the shipped ones (out-<arch>-<dir>, ns2-<arch>-<dir>);
run.sh takes the fix name as a second argument. New tests: sktest notfound
(B36), nstest redironce.

B38 (RenkuOS-only, found 2026-12-12 while building the B26 unit test):
src/tests/kits/net/netservices2/HttpProtocolTest.cpp does not compile on
main. Two `CPPUNIT_ASSERT_EQUAL(std::string_view("x"), ...text.value().String())`
lines in the chunked-body tests compare a string_view with a const char*
(gcc 15: "invalid initialization of reference of type 'const char* const&'").
They came in with 2e7652d0d2 and af9f7c296b (Dec 2-3); Haiku master doesn't have
those tests. So the netservices2 test add-on can't be built or run. Fix:
wrap the right-hand side in std::string_view(...).

Encoding fixes (2026-12-12):

| Finding | hf folder / branch | State |
|---|---|---|
| B1 | submitted/url-encode-bytes | PR #1282 (tested with urltest: main Url.h + Url.cpp, since the installed libbe has an older BUrl layout) |
| B6 | submitted/http-basic-base64 | PR #1283 |
| B27 | submitted/libnetservices2-basic-base64 | PR #1284 |

Correction: the B6/B27 int8 padding bug starts at 257 bytes (length left
1 or 2 more than a multiple of 256), not at 128; and 257 bytes correctly
have one `=` at 343, not 342 as first written in the test.

Legacy HttpRequest fixes (2026-12-12), tested on gcc2, x86, x86_64 (each alone,
all five together; S2 also on top of B36 for x86_64):

| Finding | hf folder / branch | State |
|---|---|---|
| S5 | submitted/http-status-line-short | PR #1291 |
| B8 | submitted/http-upload-progress | PR #1292 |
| S2 | submitted/http-auth-retry-limit | PR #1293 (x86_64 needs B36 to show it: 3881 -> 2 requests) |
| S4 | submitted/http-referer-strip | PR #1294 (https->http part untested: no TLS test server) |
| B9 | submitted/http-chunked-truncated | PR #1295 |

New sktest tests: chunkok, uploadbig, uploadbiglistener; loop401 prints the status.

| B14 | submitted/file-request-special-node | PR #1302 (sktest fileurl: special nodes assert -> B_NOT_SUPPORTED; dir/file/missing unchanged) |

B5 (IDNA) is not fixed yet: testing it needs the ICU development package on the
VMs (build-url.sh compiles the IDNA code out without it), which is an install on
a shared machine. The fix would also have to ignore the hyphen and DNS-length
errors that browsers ignore (UTS #46 CheckHyphens/VerifyDnsLength false), or
hosts like r3---sn-x.googlevideo.com would start failing.

Not fixed, for a decision (2026-12-12):
- B3 + B15: see above (BUrl encode flag / FileRequest decoding go together).
- B5: IDNA; needs the ICU devel package on the VMs to test (and must ignore hyphen/DNS-length errors).
- B24: an exception escaping the libnetservices2 session threads aborts the app; fixing it means deciding
  what a session does after an internal error (fail all requests, refuse new ones). HttpSession.cpp is
  also touched by four pending ns2 PRs.
- B28: the 64 MiB decompression cap (RenkuOS #879, Janos Szenfner) also stops gzip downloads to a BDataIO
  target; limiting it to in-memory bodies needs a flag through HttpParser/HttpSession; the author's call.
- B34: BUrlSynchronousRequest (private header, no in-tree callers): prints to stdout and busy-waits; a real
  fix needs a header change. Not worth a PR on its own.
- S8: cookies: no public suffix list (Domain=co.uk accepted from any .co.uk host) and substring
  domain matching on IP addresses (both existing FIXMEs). The IP part is small; a public suffix
  list needs a data file shipped and kept up to date. Added to this list 2026-12-13 (was missed).
- B17: every network request installs an empty SIGUSR1 handler for the whole team, replacing the
  application's own (existing TODO). Fixing it means another way to wake a blocked request thread.
  Added to this list 2026-12-13 (was missed).

Cookies, credential scoping, the libnetservices2 parser and the rest
(2026-12-12/13): all on main f3139561f5. Submitted 2026-12-13 as #1314-1343
(PR number beside each branch), except S3 and S13, which wait for
#1293 and #1305 to merge (their branches contain those commits). Each was tested with and without the fix on
gcc2 + x86 (VM 109) and x86_64 (VM 108); libnetservices2 on x86 and x86_64
only. Results are in each PR.md, raw output in results-2026-12-12/.

| Finding | hf folder / branch | Test | Depends on |
|---|---|---|---|
| S1 (+ S8 substring) | cookie-url-match (#1314, merged) | sktest cookies, securecookie; CookieTest | |
| S9 | cookie-secure-from-http (#1315, merged) | sktest cookies, securecookie; CookieTest (+ SecureOverwriteTest) | |
| B12 | cookie-path-match (#1316) | sktest cookies, cookieemptypath; CookieTest | |
| B13 | cookie-jar-replace-leak (#1317) | sktest cookieleak, cookieassign; CookieTest | |
| B31 | cookie-expiration-utc (#1318) | sktest cookieexpiry | |
| S3 | http-auth-same-origin | sktest credredirect, credsame | #1293 (x86_64 also #1303) |
| S6 + B40 | url-context-auth-origin (#1319) | sktest authscope, authdir | |
| S7 | url-context-cert-origin (#1320) | sktest certscope (openssl s_server) | |
| S13 | libnetservices2-redirect-credentials (#1491) | nstest authredirect, authsame, fieldredirect | #1305 (merged) |
| B18 | libnetservices2-short-body (#1321) | nstest shortbody, slowupload | |
| B19 | libnetservices2-long-header-lines (#1322) | nstest longheader, longurl | |
| B20 | libnetservices2-empty-field-value (#1323) | nstest emptyvalue; in-tree test | |
| B21 | libnetservices2-skip-1xx (#1324) | nstest early103, late103 | |
| B23 | libnetservices2-cancel-slot (#1325) | nstest cancelslot | |
| B25 | libnetservices2-read-timeout (#1326) | nstest stall, trickle | |
| B35 | libnetservices2-http-time-locale (#1327) | nstest locale | |
| S16b + B41 | libnetservices2-url-request-line (#1328) | nstest urlsplit, redirftp, redirctl | |
| S16 | http-url-request-line (#1329) | sktest urlsplit | |
| S11 | gopher-html-escape (#1330) | sktest gopherhtml | |
| S14 | url-protocol-hostname-key (#1331) | asynctest | |
| S15 + B42 | http-form-multipart-escape (#1332) | sktest formescape, upload* | |
| S10 | burl-userinfo-last-at (#1341) | urltest2, UrlTest | |
| B4 | burl-port-range (#1342) | urltest2, UrlTest | |
| B2 | burl-protocol-index (#1343) | urltest2, UrlTest | |
| B10 | http-transfer-coding (#1333) | sktest tecase | |
| B11 | http-header-size-limit (#1334) | sktest bigheader | |
| B16 | data-url-percent-decode (#1335) | sktest datatest (+ DataTest re-enabled) | |
| B7 | http-digest-cnonce (#1336) | sktest digest (RFC 2617 3.5) | |
| B29 | http-form-parse-index (#1337) | sktest formparse | |
| B30 | http-time-formats (#1338) | sktest httptime | |
| B32 | gopher-footer-output (#1339) | sktest gopherfooter | |
| B33 | geolocation-listener (#1340) | sktest geocountry | |

PR links (2026-12-13): prlinks.md (one prefilled compare link per branch,
made by prlink.pl from each PR.md) and the private page
https://claude.ai/artifact/VUJcrvTU3jNy1pqrG2hyMa built from it.

Decisions taken 2026-12-13 (user: "start with #2, 4, 6"):

| Finding | hf folder / branch | Test | State |
|---|---|---|---|
| B5 | submitted/burl-idna-uts46 (#1347) | idnatest (ICU headers unpacked into ~/ska, not installed) | submitted |
| S8, IP part | submitted/cookie-ip-exact-match (#1348) | CookieTest::IpAddressDomainTest (new) | submitted |
| B28 | b28-comment-879.md | (comment on #879) | posted 2026-12-13; Janos chose option 1 (2026-12-14) and wrote it himself as #1417 (not ours): resolved |

Still for a decision: B3+B15, B24, B34, B17; S8's public suffix part.

Closed 2026-12-13 (user: "fix B15 and close the rest"):

| Finding | Decision | Reason |
|---|---|---|
| B15 | fixed alone: file-url-percent-decode, #1372 | small, contained to file: URLs; does not need B3 |
| B3 | not fixing | `BUrl(const char*)` encodes by default; making the flag work would change every caller that passes an already encoded URL (double encoding). It has been a no-op for years. |
| B24 | not fixing now | design decision (what a session does after an internal error), in code that four open ns2 PRs touch; no in-tree user of libnetservices2. Revisit after those merge. |
| B17 | not fixing | needs another way to wake a blocked request thread; existing TODO, same in Haiku; only affects apps that use SIGUSR1. |
| B34 | not fixing | private class, no in-tree callers, fix needs a header change. |
| S8, public suffix list | not fixing | needs the public suffix list shipped and kept up to date; the IP part is #1348. |
