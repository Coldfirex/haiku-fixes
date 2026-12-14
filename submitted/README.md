# Submitted, not merged

Folders here have an open pull request on RenkuOS/Source (or a Gerrit
change). When it is merged, move the folder to `../merged/` and add its
row there; if it is closed without merging, move it to `../abandoned/`.
Not yet submitted: repo root. On hold: `../hold/`.

| Folder | RenkuOS PR | Subject | Notes |
|---|---|---|---|
| colorcontrol-archive-layout | [1374](https://github.com/RenkuOS/Source/pull/1374) | BColorControl: check what the archive constructor reads | BArchivable fuzzing |
| menufield-archive-menu | [1375](https://github.com/RenkuOS/Source/pull/1375) | BMenuField: fix the menu bar of unarchived menu fields | BArchivable fuzzing |
| picturebutton-archive | [1376](https://github.com/RenkuOS/Source/pull/1376) | BPictureButton: work without pictures from an archive | BArchivable fuzzing |
| view-unarchive-layout | [1379](https://github.com/RenkuOS/Source/pull/1379) | BView: fix unarchiving of shallow archives and of bad child lists | BArchivable fuzzing |
| splitview-archive-layout | [1380](https://github.com/RenkuOS/Source/pull/1380) | BSplitView: always have a split layout after unarchiving | BArchivable fuzzing |
| textcontrol-archive-text | [1381](https://github.com/RenkuOS/Source/pull/1381) | BTextControl: always have a text view after unarchiving | BArchivable fuzzing |
| tabview-archive-container | [1382](https://github.com/RenkuOS/Source/pull/1382) | BTabView: fix unarchiving of tab views | BArchivable fuzzing |
| picture-archive-version | [1383](https://github.com/RenkuOS/Source/pull/1383) | BPicture: do not stop the team on an archive of another version | BArchivable fuzzing |
| bmcmenubar-menufield | [1384](https://github.com/RenkuOS/Source/pull/1384) | _BMCMenuBar_: work without a menu field as parent | BArchivable fuzzing |
| channelslider-archive-counts | [1385](https://github.com/RenkuOS/Source/pull/1385) | BChannelSlider: check the channels an archive gives | BArchivable fuzzing |
| slider-hashmark-count | [1386](https://github.com/RenkuOS/Source/pull/1386) | BSlider: draw at most one hash mark per pixel | BArchivable fuzzing |
| layout-archive-items | [1387](https://github.com/RenkuOS/Source/pull/1387) | BLayout: check the items an archive names before adding them | BArchivable fuzzing |
| unarchiver-cast-ownership | [1388](https://github.com/RenkuOS/Source/pull/1388) | BUnarchiver: take ownership only of an object of the right type | BArchivable fuzzing |
| menu-window-cast | [1389](https://github.com/RenkuOS/Source/pull/1389) | BMenu: check that the window is a menu window | BArchivable fuzzing |
| gridlayout-archive-dimensions | [1390](https://github.com/RenkuOS/Source/pull/1390) | BGridLayout: check the item dimensions an archive gives | BArchivable fuzzing |
| view-delete-layout-items | [1391](https://github.com/RenkuOS/Source/pull/1391) | BView: delete the layout items of a view that has no parent | BArchivable fuzzing |
| unarchiver-legacy-archive | [1392](https://github.com/RenkuOS/Source/pull/1392) | BUnarchiver: no debugger() call for an archive without a manager | BArchivable fuzzing |
| bitmap-row-size | [1393](https://github.com/RenkuOS/Source/pull/1393) | BBitmap: refuse a row length whose bitmap size does not fit in int32 | BArchivable fuzzing |
| dragger-archive-relation | [1394](https://github.com/RenkuOS/Source/pull/1394) | BDragger: no target when the parent or child of its relation is missing | BArchivable fuzzing |
| layout-items-without-control | [1395](https://github.com/RenkuOS/Source/pull/1395) | Interface Kit: control layout items without their control | BArchivable fuzzing |
| spinner-textview-item | [1396](https://github.com/RenkuOS/Source/pull/1396) | BAbstractSpinner: make its archives unarchive | BArchivable fuzzing |
| layouter-weight-sum | [1397](https://github.com/RenkuOS/Source/pull/1397) | SimpleLayouter: count unusable weights as 0 | BArchivable fuzzing |
| tabview-view-owner | [1398](https://github.com/RenkuOS/Source/pull/1398) | Archives: one owner for the views of tabs | BArchivable fuzzing; depends on #1382, #1379 |
| menu-archive-layout | [1399](https://github.com/RenkuOS/Source/pull/1399) | BMenu: check the layout and the items an archive gives | BArchivable fuzzing |
| menuitem-no-label | [1400](https://github.com/RenkuOS/Source/pull/1400) | BMenuItem: work without a label | BArchivable fuzzing |
| texttooltip-archive | [1401](https://github.com/RenkuOS/Source/pull/1401) | BTextToolTip: make the text view when unarchiving | BArchivable fuzzing |
| unicodechar-bounded-utf8 | [1402](https://github.com/RenkuOS/Source/pull/1402) | BUnicodeChar: never read past the end in FromUTF8() | BArchivable fuzzing |
| app-init-error-message | [1377](https://github.com/RenkuOS/Source/pull/1377) | BApplication: say why the constructor failed, and exit with an error | headless boot; GUI tools exit 0 silently without app_server |
| launch-amend-init-requirement | [1371](https://github.com/RenkuOS/Source/pull/1371) | launch_daemon: don't take an amended job's requirements for a cycle | headless boot; a settings/launch override of a system job drops it (registrar: boot hangs) |
| registrar-headless-shutdown | [1362](https://github.com/RenkuOS/Source/pull/1362) | registrar: don't deadlock on shutdown without app_server | headless boot; shutdown self-deadlock without app_server |
| vfs-put-vnode-lockless | [1311](https://github.com/RenkuOS/Source/pull/1311) | vfs: drop a vnode reference without locks while others remain | perf audit; stat 162k -> 825k at 8 threads |
| low-resource-state-lockless | [1312](https://github.com/RenkuOS/Source/pull/1312) | kernel: read the low resource state without the lock while it is fresh | perf audit; cached pread 355k -> 6.7M at 8 threads |
| datagram-lost-wakeup | [1313](https://github.com/RenkuOS/Source/pull/1313) | net: wake a datagram reader that has not blocked yet | perf audit; lost UDP wakeup bug |
| raw-socket-close-wake | [1360](https://github.com/RenkuOS/Source/pull/1360) | ipv4, ipv6: wake readers of a raw socket on close, free it later | perf audit; use-after-free panic on raw socket close |
| vfs-free-vnode-writeback-ref | [1361](https://github.com/RenkuOS/Source/pull/1361) | vfs: lend a vnode a reference while free_vnode() writes it back | perf audit; forced unmount under load panic |
| signal-actions-signal-lock | [1366](https://github.com/RenkuOS/Source/pull/1366) | kernel/signal: protect signal actions with signal_lock | perf audit F23; pthread_kill 2 threads 95k -> 1.55M; needs #1275 |
| registrar-deliver-backlog | [1370](https://github.com/RenkuOS/Source/pull/1370) | registrar: send a port's queued messages before queuing new ones | perf audit F24; 300 runners x 10 ms 10% -> 80% delivered (x86_64), 11% -> 70% (32-bit) |
| vfs-fd-free-hint | [1403](https://github.com/RenkuOS/Source/pull/1403) | vfs: start the search for a free descriptor at the first free slot | perf audit F9; open/close with 8000 fds open 190k -> 831k (x86_64), 179k -> 754k (32-bit) |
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
| bfs-index-enospc | [994](https://github.com/RenkuOS/Source/pull/994) | bfs: don't commit half updated indices when the disk is full | |
| kernel-bitmap-highest-set | [1083](https://github.com/RenkuOS/Source/pull/1083) | kernel/util: fix Bitmap::GetHighestSet() on a bitmap with no bit set | stress-ng batch |
| kernel-vm-unmap-writeback | [1084](https://github.com/RenkuOS/Source/pull/1084) | kernel/vm: write back only the unmapped area's modified pages | stress-ng batch |
| kernel-fork-tls-user-memcpy | [1086](https://github.com/RenkuOS/Source/pull/1086) | kernel: don't fault on the fork()ed thread's TLS without a handler | stress-ng batch |
| kernel-mlock-no-file-wiring | [1088](https://github.com/RenkuOS/Source/pull/1088) | kernel/vm: don't wire a file mapping's pages in mlock() only to fail | stress-ng batch |
| ipv6-leave-busy-interface | [1285](https://github.com/RenkuOS/Source/pull/1285) | ipv6: let a group be left while its interface goes down | found testing the IPv6 lock-order port; interface never freed after ifconfig --delete |
| ipv6-multicast-refs | [1286](https://github.com/RenkuOS/Source/pull/1286) | ipv6: release multicast interface references outside the groups lock | port of #802 (c0f6a748ac); depends on #1285 |
| kernel-cpu-timer-disarmed | [1090](https://github.com/RenkuOS/Source/pull/1090) | kernel: report unarmed CPU-time timers as disarmed | stress-ng batch |
| kernel-fifo-serialize-readers | [1094](https://github.com/RenkuOS/Source/pull/1094) | kernel/fifo: really serialize readers | stress-ng batch |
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
| file-url-percent-decode | [1372](https://github.com/RenkuOS/Source/pull/1372) | libnetservices: percent-decode the path of file: URLs | services kit audit B15 |
| spinner-archive-settings | [1424](https://github.com/RenkuOS/Source/pull/1424) | BAbstractSpinner: read the alignment, button style and divider | fuzzing 2026-12-13 |
| font-stringwidth-zero | [1426](https://github.com/RenkuOS/Source/pull/1426) | BFont: set the widths to 0 when app_server cannot measure them | fuzzing 2026-12-13 |
| appserver-font-pixel-size | [1427](https://github.com/RenkuOS/Source/pull/1427) | app_server: keep the FreeType pixel size in range | fuzzing 2026-12-13 |
| hpkg-strings-count | [1428](https://github.com/RenkuOS/Source/pull/1428) | package: bound the string count of a package file section | fuzzing 2026-12-13 |
| hpkg-heap-chunk-count | [1429](https://github.com/RenkuOS/Source/pull/1429) | package: count heap chunks in 64 bits | fuzzing 2026-12-13 |
