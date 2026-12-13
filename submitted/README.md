# Submitted, not merged

Folders here have an open pull request on RenkuOS/Source (or a Gerrit
change). When it is merged, move the folder to `../merged/` and add its
row there; if it is closed without merging, move it to `../abandoned/`.
Not yet submitted: repo root. On hold: `../hold/`.

| Folder | RenkuOS PR | Subject | Notes |
|---|---|---|---|
| vfs-put-vnode-lockless | [1311](https://github.com/RenkuOS/Source/pull/1311) | vfs: drop a vnode reference without locks while others remain | perf audit; stat 162k -> 825k at 8 threads |
| low-resource-state-lockless | [1312](https://github.com/RenkuOS/Source/pull/1312) | kernel: read the low resource state without the lock while it is fresh | perf audit; cached pread 355k -> 6.7M at 8 threads |
| datagram-lost-wakeup | [1313](https://github.com/RenkuOS/Source/pull/1313) | net: wake a datagram reader that has not blocked yet | perf audit; lost UDP wakeup bug |
| expander-settings | [1193](https://github.com/RenkuOS/Source/pull/1193) | Expander: do not overflow the name buffer reading the settings | app audit |
| tcp-shutdown-wakes-reader | [1204](https://github.com/RenkuOS/Source/pull/1204) | tcp: wake readers on shutdown(SHUT_RD) | kernel; found by libnetapi stress; needed by #1205 |
| codycam-ftp-iac | [1272](https://github.com/RenkuOS/Source/pull/1272) | CodyCam: read Telnet commands in FTP replies byte by byte | follow-up to #1199 review (atomozero); app audit |
| netservices2-test-build | [1276](https://github.com/RenkuOS/Source/pull/1276) | tests/netservices2: make the malformed framing test build and pass | services kit audit B38; needed to build the B26 unit test lines |
| url-encode-bytes | [1282](https://github.com/RenkuOS/Source/pull/1282) | BUrl: percent-encode every byte as two hex digits | services kit audit B1 |
| http-basic-base64 | [1283](https://github.com/RenkuOS/Source/pull/1283) | libnetservices: use the standard base64 alphabet for Basic auth | services kit audit B6 |
| libnetservices2-basic-base64 | [1284](https://github.com/RenkuOS/Source/pull/1284) | libnetservices2: use the standard base64 alphabet for Basic auth | services kit audit B27 |
| http-status-line-short | [1291](https://github.com/RenkuOS/Source/pull/1291) | libnetservices: don't read past a status line without a reason phrase | services kit audit S5 |
| http-upload-progress | [1292](https://github.com/RenkuOS/Source/pull/1292) | libnetservices: only report upload progress to a listener | services kit audit B8 |
| http-auth-retry-limit | [1293](https://github.com/RenkuOS/Source/pull/1293) | libnetservices: retry a 401 with credentials only once | services kit audit S2 |
| http-referer-strip | [1294](https://github.com/RenkuOS/Source/pull/1294) | libnetservices: keep credentials and fragment out of the Referer | services kit audit S4 |
| http-chunked-truncated | [1295](https://github.com/RenkuOS/Source/pull/1295) | libnetservices: fail a chunked response cut before its last chunk | services kit audit B9 |
| netapi-resolver-cache-lru | [1277](https://github.com/RenkuOS/Source/pull/1277) | libnetapi: make the resolver cache really LRU | libnetapi audit item 4 |
| udp-free-multicast | [1114](https://github.com/RenkuOS/Source/pull/1114) | udp: let ipv4 leave a socket's multicast groups when it is freed | stacked on #802; close-while-joined panic fix |
| bfs-index-enospc | [994](https://github.com/RenkuOS/Source/pull/994) | bfs: don't commit half updated indices when the disk is full | |
| hid-precision-touchpad | [1019](https://github.com/RenkuOS/Source/pull/1019) | hid_shared: add a protocol handler for Precision Touchpads | depends on #1010 |
| udp-bind-connected | [1039](https://github.com/RenkuOS/Source/pull/1039) | udp: allow a connected endpoint beside another on the same address |  |
| tcp-local-throughput | [1041](https://github.com/RenkuOS/Source/pull/1041) | tcp: fix window update handling, short delayed ACK on local routes | 4 commits |
| xhci-controller-gone | [1043](https://github.com/RenkuOS/Source/pull/1043) | xhci: handle a controller that has left the bus |  |
| libroot-abort-reraise | [1082](https://github.com/RenkuOS/Source/pull/1082) | libroot: make abort() terminate even when a SIGABRT handler returns | stress-ng batch |
| kernel-bitmap-highest-set | [1083](https://github.com/RenkuOS/Source/pull/1083) | kernel/util: fix Bitmap::GetHighestSet() on a bitmap with no bit set | stress-ng batch |
| kernel-vm-unmap-writeback | [1084](https://github.com/RenkuOS/Source/pull/1084) | kernel/vm: write back only the unmapped area's modified pages | stress-ng batch |
| kernel-fork-tls-user-memcpy | [1086](https://github.com/RenkuOS/Source/pull/1086) | kernel: don't fault on the fork()ed thread's TLS without a handler | stress-ng batch |
| kernel-vfs-publish-vnode-cleanup | [1087](https://github.com/RenkuOS/Source/pull/1087) | vfs: fix the cleanup when publish_vnode() fails to create sub vnodes | stress-ng batch |
| kernel-mlock-no-file-wiring | [1088](https://github.com/RenkuOS/Source/pull/1088) | kernel/vm: don't wire a file mapping's pages in mlock() only to fail | stress-ng batch |
| mlock-private-cow | [1273](https://github.com/RenkuOS/Source/pull/1273) | kernel/vm: copy a private mapping's pages before mlock() wires them | follow-up to #1088 review; depends on #1088 |
| ipv6-leave-busy-interface | [1285](https://github.com/RenkuOS/Source/pull/1285) | ipv6: let a group be left while its interface goes down | found testing the IPv6 lock-order port; interface never freed after ifconfig --delete |
| ipv6-multicast-refs | [1286](https://github.com/RenkuOS/Source/pull/1286) | ipv6: release multicast interface references outside the groups lock | port of #802 (c0f6a748ac); depends on #1285 |
| libroot-brk-foreign-area | [1089](https://github.com/RenkuOS/Source/pull/1089) | libroot: don't let brk() and sbrk() resize other areas | stress-ng batch |
| kernel-cpu-timer-disarmed | [1090](https://github.com/RenkuOS/Source/pull/1090) | kernel: report unarmed CPU-time timers as disarmed | stress-ng batch |
| vfs-chroot-not-directory | [1093](https://github.com/RenkuOS/Source/pull/1093) | vfs: chroot() to something that is not a directory fails with ENOTDIR | stress-ng batch |
| kernel-fifo-serialize-readers | [1094](https://github.com/RenkuOS/Source/pull/1094) | kernel/fifo: really serialize readers | stress-ng batch |
| net-server-dhcp-deadlock | [1130](https://github.com/RenkuOS/Source/pull/1130) | net_server: do not wait for replies in the DHCP negotiator | TODO.md deadlock; overlaps #947, #945 |
| ffmpeg-decoder-drain | [1159](https://github.com/RenkuOS/Source/pull/1159) | ffmpeg: drain the audio decoder at the end of the stream | FLAC last frame on reading; depends on #1158 |
| nvmm-user-copy-order | [1234](https://github.com/RenkuOS/Source/pull/1234) | nvmm: copy to and from user memory in the right direction | kernel heap/stack leak; CPUID/TPR configuration never worked; NVMM audit |
| ipv4-multicast-if-getsockopt | [1290](https://github.com/RenkuOS/Source/pull/1290) | ipv4: read the IP_MULTICAST_IF address under the groups lock | getsockopt use-after-free; send path = #1112, IPv6 = issue #1142 |
| file-request-special-node | [1302](https://github.com/RenkuOS/Source/pull/1302) | libnetservices: refuse file: URLs to nodes that are not files or folders | services-kit audit B14; file:///dev/null assert abort |
| http-stop-on-error-init | [1303](https://github.com/RenkuOS/Source/pull/1303) | libnetservices: initialize the HTTP stop-on-error option | services-kit audit B36; hides S2 on x86_64 |
| libnetservices2-serializer-types | [1304](https://github.com/RenkuOS/Source/pull/1304) | libnetservices2: missing type in HttpSerializer.h | cherry-pick of Haiku 3aaa0b4fa4 |
| libnetservices2-redirect-limit | [1305](https://github.com/RenkuOS/Source/pull/1305) | libnetservices2: count redirects down | services-kit audit S12; endless redirect loop |
| libnetservices2-result-sem | [1306](https://github.com/RenkuOS/Source/pull/1306) | libnetservices2: delete the result semaphore with the result | services-kit audit B22; one semaphore leaked per request |
| libnetservices2-field-move | [1307](https://github.com/RenkuOS/Source/pull/1307) | libnetservices2: keep the value when move-assigning an HTTP field | services-kit audit B26; test needs #1276 |
| cookie-url-match | [1314](https://github.com/RenkuOS/Source/pull/1314) | libnetservices: only return cookies valid for the URL | services kit audit S1 |
| cookie-secure-from-http | [1315](https://github.com/RenkuOS/Source/pull/1315) | libnetservices: don't let http:// set or overlay Secure cookies | services kit audit S9 |
| cookie-path-match | [1316](https://github.com/RenkuOS/Source/pull/1316) | libnetservices: match a cookie path against the whole request path | services kit audit B12 |
| cookie-jar-replace-leak | [1317](https://github.com/RenkuOS/Source/pull/1317) | libnetservices: free replaced cookies and old cookie lists | services kit audit B13 |
| cookie-expiration-utc | [1318](https://github.com/RenkuOS/Source/pull/1318) | libnetservices: return cookie expiration dates in UTC | services kit audit B31 |
| url-context-auth-origin | [1319](https://github.com/RenkuOS/Source/pull/1319) | libnetservices: keep context authentications per scheme and port | services kit audit S6, B40 |
| url-context-cert-origin | [1320](https://github.com/RenkuOS/Source/pull/1320) | libnetservices: bind certificate exceptions to the origin | services kit audit S7 |
| libnetservices2-short-body | [1321](https://github.com/RenkuOS/Source/pull/1321) | libnetservices2: fail a request whose body is shorter than its size | services kit audit B18 |
| libnetservices2-long-header-lines | [1322](https://github.com/RenkuOS/Source/pull/1322) | libnetservices2: allow header lines longer than 8 KiB | services kit audit B19 |
| libnetservices2-empty-field-value | [1323](https://github.com/RenkuOS/Source/pull/1323) | libnetservices2: accept empty field values and HTAB inside them | services kit audit B20 |
| libnetservices2-skip-1xx | [1324](https://github.com/RenkuOS/Source/pull/1324) | libnetservices2: skip interim 1xx responses | services kit audit B21 |
| libnetservices2-cancel-slot | [1325](https://github.com/RenkuOS/Source/pull/1325) | libnetservices2: cancel the request that was asked for | services kit audit B23 |
| libnetservices2-read-timeout | [1326](https://github.com/RenkuOS/Source/pull/1326) | libnetservices2: time out requests that stop making progress | services kit audit B25 |
| libnetservices2-http-time-locale | [1327](https://github.com/RenkuOS/Source/pull/1327) | libnetservices2: parse and format HTTP dates in the POSIX locale | services kit audit B35 |
| libnetservices2-url-request-line | [1328](https://github.com/RenkuOS/Source/pull/1328) | libnetservices2: refuse a URL that would split the request | services kit audit S16, B41 |
| http-url-request-line | [1329](https://github.com/RenkuOS/Source/pull/1329) | libnetservices: do not send a URL that would split the request | services kit audit S16 |
| gopher-html-escape | [1330](https://github.com/RenkuOS/Source/pull/1330) | libnetservices: escape gopher menus fully when turning them into HTML | services kit audit S11 |
| url-protocol-hostname-key | [1331](https://github.com/RenkuOS/Source/pull/1331) | libnetservices: read the resolved address under the key it is sent with | services kit audit S14 |
| http-form-multipart-escape | [1332](https://github.com/RenkuOS/Source/pull/1332) | libnetservices: escape multipart part headers and use a random boundary | services kit audit S15, B42 |
| http-transfer-coding | [1333](https://github.com/RenkuOS/Source/pull/1333) | libnetservices: read transfer and content codings as lists | services kit audit B10 |
| http-header-size-limit | [1334](https://github.com/RenkuOS/Source/pull/1334) | libnetservices: limit the size of HTTP response headers | services kit audit B11 |
| data-url-percent-decode | [1335](https://github.com/RenkuOS/Source/pull/1335) | libnetservices: percent-decode data: URLs | services kit audit B16 |
| http-digest-cnonce | [1336](https://github.com/RenkuOS/Source/pull/1336) | libnetservices: make Digest authentication follow the RFCs | services kit audit B7 |
| http-form-parse-index | [1337](https://github.com/RenkuOS/Source/pull/1337) | libnetservices: parse form strings longer than 32767 bytes | services kit audit B29 |
| http-time-formats | [1338](https://github.com/RenkuOS/Source/pull/1338) | libnetservices: write and read HTTP dates in the documented formats | services kit audit B30 |
| gopher-footer-output | [1339](https://github.com/RenkuOS/Source/pull/1339) | libnetservices: fix the end of Gopher menu pages | services kit audit B32 |
| geolocation-listener | [1340](https://github.com/RenkuOS/Source/pull/1340) | libnetservices: wait for geolocation requests with wait_for_thread() | services kit audit B33 |
| burl-userinfo-last-at | [1341](https://github.com/RenkuOS/Source/pull/1341) | BUrl: end the user information at the last '@' | services kit audit S10 |
| burl-port-range | [1342](https://github.com/RenkuOS/Source/pull/1342) | BUrl: refuse ports above 65535 | services kit audit B4 |
| burl-protocol-index | [1343](https://github.com/RenkuOS/Source/pull/1343) | BUrl: check all of a long scheme | services kit audit B2 |
| burl-idna-uts46 | [1347](https://github.com/RenkuOS/Source/pull/1347) | BUrl: convert international host names as browsers do | services kit audit B5 |
| cookie-ip-exact-match | [1348](https://github.com/RenkuOS/Source/pull/1348) | libnetservices: match IP address cookie domains exactly | services kit audit S8 |
