# Submitted, not merged

Folders here have an open pull request on RenkuOS/Source (or a Gerrit
change). When it is merged, move the folder to `../merged/` and add its
row there; if it is closed without merging, move it to `../abandoned/`.
Not yet submitted: repo root. On hold: `../hold/`.

| Folder | RenkuOS PR | Subject | Notes |
|---|---|---|---|
| http-auth-same-origin | [1459](https://github.com/RenkuOS/Source/pull/1459) | libnetservices: keep request credentials to the URL's origin | services kit audit S3; was held until #1293 merged |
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
| registrar-stale-gui-context | [1433](https://github.com/RenkuOS/Source/pull/1433) | registrar: don't hang on shutdown after an app_server restart | headless boot follow-up; desktop shutdown hang after an app_server restart; depends on #1362 |
| registrar-headless-shutdown | [1362](https://github.com/RenkuOS/Source/pull/1362) | registrar: don't deadlock on shutdown without app_server | headless boot; shutdown self-deadlock without app_server |
| vfs-put-vnode-lockless | [1311](https://github.com/RenkuOS/Source/pull/1311) | vfs: drop a vnode reference without locks while others remain | perf audit; stat 162k -> 825k at 8 threads |
| low-resource-state-lockless | [1312](https://github.com/RenkuOS/Source/pull/1312) | kernel: read the low resource state without the lock while it is fresh | perf audit; cached pread 355k -> 6.7M at 8 threads |
| raw-socket-close-wake | [1360](https://github.com/RenkuOS/Source/pull/1360) | ipv4, ipv6: wake readers of a raw socket on close, free it later | perf audit; use-after-free panic on raw socket close |
| vfs-free-vnode-writeback-ref | [1361](https://github.com/RenkuOS/Source/pull/1361) | vfs: lend a vnode a reference while free_vnode() writes it back | perf audit; forced unmount under load panic |
| nvme-request-double-notify | [1513](https://github.com/RenkuOS/Source/pull/1513) | nvme_disk: fix two panics after a failed I/O request | laptop lockup 2026-12-15; tested with #1361 |
| libnetservices2-redirect-credentials | [1491](https://github.com/RenkuOS/Source/pull/1491) | libnetservices2: drop credentials on a redirect to another origin | services-kit audit S13; on main after #1305 |
| signal-actions-signal-lock | [1366](https://github.com/RenkuOS/Source/pull/1366) | kernel/signal: protect signal actions with signal_lock | perf audit F23; pthread_kill 2 threads 95k -> 1.55M; #1275 merged, rebased 2026-12-15 |
| registrar-deliver-backlog | [1370](https://github.com/RenkuOS/Source/pull/1370) | registrar: send a port's queued messages before queuing new ones | perf audit F24; 300 runners x 10 ms 10% -> 80% delivered (x86_64), 11% -> 70% (32-bit) |
| vfs-fd-free-hint | [1403](https://github.com/RenkuOS/Source/pull/1403) | vfs: start the search for a free descriptor at the first free slot | perf audit F9; open/close with 8000 fds open 190k -> 831k (x86_64), 179k -> 754k (32-bit) |
| http-chunked-truncated | [1295](https://github.com/RenkuOS/Source/pull/1295) | libnetservices: fail a chunked response cut before its last chunk | services kit audit B9 |
| kernel-bitmap-highest-set | [1083](https://github.com/RenkuOS/Source/pull/1083) | kernel/util: fix Bitmap::GetHighestSet() on a bitmap with no bit set | stress-ng batch |
| kernel-fifo-serialize-readers | [1094](https://github.com/RenkuOS/Source/pull/1094) | kernel/fifo: really serialize readers | stress-ng batch |
| nvmm-user-copy-order | [1234](https://github.com/RenkuOS/Source/pull/1234) | nvmm: copy to and from user memory in the right direction | kernel heap/stack leak; CPUID/TPR configuration never worked; NVMM audit |
| libnetservices2-field-move | [1307](https://github.com/RenkuOS/Source/pull/1307) | libnetservices2: keep the value when move-assigning an HTTP field | services-kit audit B26; test needs #1276 |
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
| libroot-user-mutex-release | [1464](https://github.com/RenkuOS/Source/pull/1464) | user mutexes: unlocking releases the mutex, lockers spin briefly (port of air/OS bffd3e0) | perf-audit F27 2026-12-14 |
| libroot-user-mutex-contention-test | [1477](https://github.com/RenkuOS/Source/pull/1477) | libroot: test contended user mutexes (split from #1464, stacked on it) | perf-audit F27 2026-12-14 |
| libroot-rwlock-reader-fast-path | [1465](https://github.com/RenkuOS/Source/pull/1465) | libroot: let rw_lock readers in without taking the mutex (after #1464) | perf-audit F27 2026-12-14 |
| expander-output-poll | [1479](https://github.com/RenkuOS/Source/pull/1479) | Expander: wait for output with poll(), let the window set the pace | follow-up to #1195 (phoudoin) 2026-12-14 |
| bfs-file-map-unaligned | [1492](https://github.com/RenkuOS/Source/pull/1492) | bfs: don't map a file beyond its last block | BFS fuzzing 2026-12-15 |
| bfs-double-indirect-port | [1493](https://github.com/RenkuOS/Source/pull/1493) | bfs: keep the blocks of files in the double indirect range | BFS fuzzing 2026-12-15 |
| bfs-free-cookie-deleted | [1494](https://github.com/RenkuOS/Source/pull/1494) | bfs: do not index an inode removed while it was being closed | BFS fuzzing 2026-12-15 |
| bfs-abort-used-blocks | [1495](https://github.com/RenkuOS/Source/pull/1495) | bfs: restore the count of used blocks when a transaction aborts | BFS fuzzing 2026-12-15 |
| bfs-superblock-check | [1496](https://github.com/RenkuOS/Source/pull/1496) | bfs: check the super block before using its values | BFS fuzzing 2026-12-15 |
| bfs-block-range | [1498](https://github.com/RenkuOS/Source/pull/1498) | bfs: do not ask the block cache for blocks that are not on the volume | BFS fuzzing 2026-12-15 |
| bfs-allocated-size | [1499](https://github.com/RenkuOS/Source/pull/1499) | bfs: check an inode's data stream sizes when reading the inode | BFS fuzzing 2026-12-15 |
| bfs-inode-small-data | [1500](https://github.com/RenkuOS/Source/pull/1500) | bfs: check an inode's small data items when reading the inode | BFS fuzzing 2026-12-15 |
| bfs-inode-self-run | [1501](https://github.com/RenkuOS/Source/pull/1501) | bfs: an inode's block_run must name the block it is read from | BFS fuzzing 2026-12-15 |
| bfs-inode-alloc-in-use | [1502](https://github.com/RenkuOS/Source/pull/1502) | bfs: don't give a new inode the ID of a vnode in use | BFS fuzzing 2026-12-15 |
| bfs-btree-node-size | [1503](https://github.com/RenkuOS/Source/pull/1503) | bfs: check the B+tree header sizes before using them | BFS fuzzing 2026-12-15 |
| bfs-btree-walk-bound | [1504](https://github.com/RenkuOS/Source/pull/1504) | bfs: stop B+tree walks that run in a cycle | BFS fuzzing 2026-12-15 |
| bfs-btree-duplicates | [1505](https://github.com/RenkuOS/Source/pull/1505) | bfs: check duplicate fragment links before using them | BFS fuzzing 2026-12-15 |
| bfs-btree-remove-key | [1506](https://github.com/RenkuOS/Source/pull/1506) | bfs: check that a removed B+tree key lies within the node's keys | BFS fuzzing 2026-12-15 |
| bfs-index-tree | [1507](https://github.com/RenkuOS/Source/pull/1507) | bfs: refuse an index that has no B+tree | BFS fuzzing 2026-12-15 |
| bfs-checkblocks-bound | [1508](https://github.com/RenkuOS/Source/pull/1508) | bfs: CheckBlocks() must not read past the allocation groups | BFS fuzzing 2026-12-15 |
| bfs-treecheck-levels | [1509](https://github.com/RenkuOS/Source/pull/1509) | bfs: limit the B+tree levels TreeCheck allocates for | BFS fuzzing 2026-12-15 |
| bfs-reserved-repair | [1510](https://github.com/RenkuOS/Source/pull/1510) | bfs: reserve only the free blocks when repairing the reserved area | BFS fuzzing 2026-12-15 |
| bfs-visitor-vnode-refs | [1511](https://github.com/RenkuOS/Source/pull/1511) | bfs: put on the walker's stack only nodes it holds a reference to | BFS fuzzing 2026-12-15 |
| bfs-visitor-dir-cycle | [1512](https://github.com/RenkuOS/Source/pull/1512) | bfs: do not walk a directory twice in FileSystemVisitor | BFS fuzzing 2026-12-15 |
| rng-secure-random-sources | [1289](https://github.com/RenkuOS/Source/pull/1289) | kernel: mix real randomness into secure_get_random() | see STATUS |
| sched-latency-core-index | [1296](https://github.com/RenkuOS/Source/pull/1296) | scheduler: don't pick a negative core in the latency estimate | see STATUS |
| sched-mode-root-check | [1297](https://github.com/RenkuOS/Source/pull/1297) | scheduler: only root may change the scheduler mode | see STATUS |
| tcp-reset-unaccepted | [1523](https://github.com/RenkuOS/Source/pull/1523) | tcp: reset connections that were never accepted | found with iperf3, 2026-12-15 |
| page-writer-foreign-page | [1525](https://github.com/RenkuOS/Source/pull/1525) | kernel/vm: page writer must not take pages of another queue | two-disk soak, 2026-12-15 |
