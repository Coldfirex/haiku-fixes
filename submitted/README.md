# Submitted, not merged

Folders here have an open pull request on RenkuOS/Source (or a Gerrit
change). When it is merged, move the folder to `../merged/` and add its
row there; if it is closed without merging, move it to `../abandoned/`.
Not yet submitted: repo root. On hold: `../hold/`.

| Folder | RenkuOS PR | Subject | Notes |
|---|---|---|---|
| codycam-settings-window | [1178](https://github.com/RenkuOS/Source/pull/1178) | CodyCam: fit the video settings window to the controls | user confirmed with camera; app audit |
| stylededit-find-window | [1179](https://github.com/RenkuOS/Source/pull/1179) | StyledEdit: close the Find and Replace windows with their document | use-after-free; app audit |
| stylededit-message-leaks | [1180](https://github.com/RenkuOS/Source/pull/1180) | StyledEdit: fix message leaks and an uninitialized flag | branch stylededit-status-leak; app audit |
| expander-gz-rule | [1192](https://github.com/RenkuOS/Source/pull/1192) | Expander: expand .gz and .bz2 into the destination folder (from Haiku) | upstream import bf3938dd4a; command injection; app audit |
| expander-settings | [1193](https://github.com/RenkuOS/Source/pull/1193) | Expander: do not overflow the name buffer reading the settings | app audit |
| expander-output | [1195](https://github.com/RenkuOS/Source/pull/1195) | Expander: read the command's output as fast as it comes | 42 s -> 19 s for 20000 files; app audit |
| codycam-ftp-reply | [1199](https://github.com/RenkuOS/Source/pull/1199) | CodyCam: stop reading an FTP reply when the server closes | endless loop / short-line abort; app audit |
| tcp-shutdown-wakes-reader | [1204](https://github.com/RenkuOS/Source/pull/1204) | tcp: wake readers on shutdown(SHUT_RD) | kernel; found by libnetapi stress; needed by #1205 |
| netapi-socketmessenger-io | [1205](https://github.com/RenkuOS/Source/pull/1205) | libnetapi: make BSocketMessenger work with large messages, several senders and a connected peer | 3 commits; last needs #1204; libnetapi audit |
| netapi-address-bounds | [1206](https://github.com/RenkuOS/Source/pull/1206) | libnetapi: bound BNetworkAddress lengths | heap overrun, fuzzer-found; libnetapi audit |
| netapi-prefix-length | [1207](https://github.com/RenkuOS/Source/pull/1207) | libnetapi: fix IPv6 PrefixLength and link-level operator< | libnetapi audit |
| netapi-ipv6-brackets | [1208](https://github.com/RenkuOS/Source/pull/1208) | libnetapi: accept bracketed IPv6 addresses in the resolver | libnetapi audit |
| netapi-settings-disabled | [1209](https://github.com/RenkuOS/Source/pull/1209) | libnetapi: honour "disabled" for network services | libnetapi audit |
| netapi-r5-classes | [1210](https://github.com/RenkuOS/Source/pull/1210) | libnetapi: fix BNetBuffer, BNetAddress and BNetEndpoint round trips | libnetapi audit |
| netapi-dns-cache-expiry | [1211](https://github.com/RenkuOS/Source/pull/1211) | libbnetapi: NetworkAddressResolver checks for too old cached entries | cherry-pick of Haiku e6705d2831; libnetapi audit |
| netapi-securesocket-copy | [1212](https://github.com/RenkuOS/Source/pull/1212) | libnetapi: don't share the TLS session in BSecureSocket's copy | libnetapi audit code-read item |
| netapi-wireless-network | [1213](https://github.com/RenkuOS/Source/pull/1213) | libnetapi: fix wireless_network flags and SSID copies | libnetapi audit code-read items |
| netapi-persistent-network-cookie | [1214](https://github.com/RenkuOS/Source/pull/1214) | libnetapi: advance the cookie in GetNextPersistentNetwork() | libnetapi audit item 1 |
| netapi-abstractsocket-copy | [1215](https://github.com/RenkuOS/Source/pull/1215) | libnetapi: fix BAbstractSocket's copy constructor | libnetapi audit item 2 |
| netapi-device-scan | [1216](https://github.com/RenkuOS/Source/pull/1216) | libnetapi: time out BNetworkDevice::Scan() waits | libnetapi audit item 3 |
| netapi-proxy-route-checks | [1217](https://github.com/RenkuOS/Source/pull/1217) | libnetapi: proxy CONNECT host and route source checks | libnetapi audit items 6+7 |
| netapi-addresstest-size | [1218](https://github.com/RenkuOS/Source/pull/1218) | NetAddressTest: check BNetAddress's R5 size on 32-bit only | libnetapi audit item 9; test only |
| netapi-socketmessenger-size | [1219](https://github.com/RenkuOS/Source/pull/1219) | libnetapi: bound the size of BSocketMessenger messages | libnetapi audit item 5; stacked on #1205 |
| udp-free-multicast | [1114](https://github.com/RenkuOS/Source/pull/1114) | udp: let ipv4 leave a socket's multicast groups when it is freed | stacked on #802; close-while-joined panic fix |
| bfs-index-enospc | [994](https://github.com/RenkuOS/Source/pull/994) | bfs: don't commit half updated indices when the disk is full | |
| hid-precision-touchpad | [1019](https://github.com/RenkuOS/Source/pull/1019) | hid_shared: add a protocol handler for Precision Touchpads | depends on #1010 |
| udp-bind-connected | [1039](https://github.com/RenkuOS/Source/pull/1039) | udp: allow a connected endpoint beside another on the same address |  |
| udp-receive-buffer | [1040](https://github.com/RenkuOS/Source/pull/1040) | udp: default to a 128 KB receive buffer |  |
| tcp-local-throughput | [1041](https://github.com/RenkuOS/Source/pull/1041) | tcp: fix window update handling, short delayed ACK on local routes | 4 commits |
| xhci-controller-gone | [1043](https://github.com/RenkuOS/Source/pull/1043) | xhci: handle a controller that has left the bus |  |
| pty-open-not-session-leader | [1077](https://github.com/RenkuOS/Source/pull/1077) | pty: let a process that is not a session leader open a pty follower | stress-ng batch |
| tty-tcdrain-break | [1078](https://github.com/RenkuOS/Source/pull/1078) | tty: make tcdrain() not set a break, and tcsendbreak() send one | stress-ng batch; stacked on #1077 |
| tcp-send-autosize | [1079](https://github.com/RenkuOS/Source/pull/1079) | tcp: grow the send buffer with the connection | stress-ng batch |
| unix-stream-full-send | [1080](https://github.com/RenkuOS/Source/pull/1080) | unix: complete blocking stream sends, and EPIPE after the peer closed | stress-ng batch |
| udp-sendto-any | [1081](https://github.com/RenkuOS/Source/pull/1081) | udp: send to INADDR_ANY as to the loopback address | stress-ng batch |
| libroot-abort-reraise | [1082](https://github.com/RenkuOS/Source/pull/1082) | libroot: make abort() terminate even when a SIGABRT handler returns | stress-ng batch |
| kernel-bitmap-highest-set | [1083](https://github.com/RenkuOS/Source/pull/1083) | kernel/util: fix Bitmap::GetHighestSet() on a bitmap with no bit set | stress-ng batch |
| kernel-vm-unmap-writeback | [1084](https://github.com/RenkuOS/Source/pull/1084) | kernel/vm: write back only the unmapped area's modified pages | stress-ng batch |
| kernel-fork-tls-user-memcpy | [1086](https://github.com/RenkuOS/Source/pull/1086) | kernel: don't fault on the fork()ed thread's TLS without a handler | stress-ng batch |
| kernel-vfs-publish-vnode-cleanup | [1087](https://github.com/RenkuOS/Source/pull/1087) | vfs: fix the cleanup when publish_vnode() fails to create sub vnodes | stress-ng batch |
| kernel-mlock-no-file-wiring | [1088](https://github.com/RenkuOS/Source/pull/1088) | kernel/vm: don't wire a file mapping's pages in mlock() only to fail | stress-ng batch |
| libroot-brk-foreign-area | [1089](https://github.com/RenkuOS/Source/pull/1089) | libroot: don't let brk() and sbrk() resize other areas | stress-ng batch |
| kernel-cpu-timer-disarmed | [1090](https://github.com/RenkuOS/Source/pull/1090) | kernel: report unarmed CPU-time timers as disarmed | stress-ng batch |
| kernel-vm-reserve-pages-wakeup | [1092](https://github.com/RenkuOS/Source/pull/1092) | kernel/vm: wake the page daemon before preparing to wait for pages | stress-ng batch |
| vfs-chroot-not-directory | [1093](https://github.com/RenkuOS/Source/pull/1093) | vfs: chroot() to something that is not a directory fails with ENOTDIR | stress-ng batch |
| kernel-fifo-serialize-readers | [1094](https://github.com/RenkuOS/Source/pull/1094) | kernel/fifo: really serialize readers | stress-ng batch |
| showimage-large-images | [1120](https://github.com/RenkuOS/Source/pull/1120) | ShowImage, JPEGTranslator: open pictures too large for a BBitmap | app_server 16-bit scaler seam is a separate TODO |
| net-server-dhcp-deadlock | [1130](https://github.com/RenkuOS/Source/pull/1130) | net_server: do not wait for replies in the DHCP negotiator | TODO.md deadlock; overlaps #947, #945 |
| appserver-wide-scale | [1124](https://github.com/RenkuOS/Source/pull/1124) | app_server: draw scaled bitmaps wider than 16384 pixels correctly | seam seen with #1120 reduced images |
| mediaplayer-playlist-readers | [1132](https://github.com/RenkuOS/Source/pull/1132) | MediaPlayer: fix reading m3u and pls playlists | mediaplayer audit |
| mediaplayer-channel-converter | [1133](https://github.com/RenkuOS/Source/pull/1133) | MediaPlayer: fix converting between channel counts | mediaplayer audit |
| mediaplayer-srt-leaks | [1134](https://github.com/RenkuOS/Source/pull/1134) | MediaPlayer: keep the last SRT subtitle, fix small leaks | mediaplayer audit |
| mediaplayer-video-track-size | [1135](https://github.com/RenkuOS/Source/pull/1135) | MediaPlayer: fix crashes when switching video tracks | mediaplayer audit |
| mediaconverter-quality-value | [1145](https://github.com/RenkuOS/Source/pull/1145) | MediaConverter: use the quality slider values | mediaconverter audit |
| mediaconverter-video-quality-label | [1146](https://github.com/RenkuOS/Source/pull/1146) | MediaConverter: fix the inverted "Video quality not supported" check | mediaconverter audit |
| mediaconverter-output-name | [1147](https://github.com/RenkuOS/Source/pull/1147) | MediaConverter: keep the extension when making the output name unique | mediaconverter audit |
| mediaconverter-minor-fixes | [1148](https://github.com/RenkuOS/Source/pull/1148) | MediaConverter: small fixes (leaked messages, blocking alerts, file info) | mediaconverter audit |
| mediaconverter-info-own-file | [1149](https://github.com/RenkuOS/Source/pull/1149) | MediaConverter: read the file info with a BMediaFile of its own | mediaconverter audit |
| mediaconverter-convert-errors | [1150](https://github.com/RenkuOS/Source/pull/1150) | MediaConverter: handle failed and cancelled conversions | mediaconverter audit |
| mediaconverter-trim | [1151](https://github.com/RenkuOS/Source/pull/1151) | MediaConverter: apply start/end times to the selected file only | mediaconverter audit; depends on #1150 |
| ffmpeg-audio-frame-format | [1153](https://github.com/RenkuOS/Source/pull/1153) | ffmpeg: set the sample format and channel layout of audio frames to encode | audio encoding; planar formats, drain, #18233 follow |
| ffmpeg-audio-planar | [1154](https://github.com/RenkuOS/Source/pull/1154) | ffmpeg: convert audio for encoders that take another sample format | audio encoding; depends on #1153 |
| ffmpeg-codec-header | [1156](https://github.com/RenkuOS/Source/pull/1156) | media: pass the encoder's codec header data to the writer | Trac #18233; depends on #1154 |
| ffmpeg-encoder-drain | [1157](https://github.com/RenkuOS/Source/pull/1157) | media: drain the encoder when a track is finished | audio encoding; depends on #1156 |
| media-chunkcache-end | [1158](https://github.com/RenkuOS/Source/pull/1158) | media: return the reader's error when the chunk cache is empty | end of stream "Out of memory"; independent |
| ffmpeg-decoder-drain | [1159](https://github.com/RenkuOS/Source/pull/1159) | ffmpeg: drain the audio decoder at the end of the stream | FLAC last frame on reading; depends on #1158 |
| ffmpeg-audio-frame-size | [1160](https://github.com/RenkuOS/Source/pull/1160) | ffmpeg: give the writer the audio encoder's frame size | AVI + FLAC size; depends on #1157 |
| ffmpeg-lossy-audio | [1164](https://github.com/RenkuOS/Source/pull/1164) | ffmpeg: offer Vorbis and MP3 encoders, and write MP3 files | Trac #9616 Vorbis/MP3; depends on #1160 |
| ffmpeg-video-codec-header | [1165](https://github.com/RenkuOS/Source/pull/1165) | ffmpeg: pass video encoders' codec header to the writer too | Theora in ogv/mkv/avi; depends on #1164 |
| ffmpeg-encoder-threads | [1168](https://github.com/RenkuOS/Source/pull/1168) | ffmpeg: encode video with slice threads on all CPUs | Trac #11657 (a); independent |
