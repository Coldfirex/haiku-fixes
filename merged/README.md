# Merged upstream

These issues landed in haiku.git. Keep the folder as a record.
Do not re-push. Do not `git apply` them on current master.

Nothing from this series is still open on Gerrit.

| Folder | Gerrit | haiku.git | Subject |
|---|---|---|---|
| virtio-gpu-detach-backing | [11771](https://review.haiku-os.org/c/haiku/+/11771) | `0438319c` | virtio_gpu: initialize detach_backing command |
| virtio-gpu-mutex-uninit | [11776](https://review.haiku-os.org/c/haiku/+/11776) | `768d4e6c` | virtio_gpu: destroy commandLock if interrupt setup fails |
| virtio-gpu-clone-fd | [11783](https://review.haiku-os.org/c/haiku/+/11783) | `55d56e03` | virtio_gpu accelerant: do not close clone fd twice |
| virtio-free-id | [11784](https://review.haiku-os.org/c/haiku/+/11784) | `bf90d383` | virtio_net: free device id if publish_device fails |
| arp-request-buffer-dtor | [11789](https://review.haiku-os.org/c/haiku/+/11789) | `6c10ad5b` | arp: free request_buffer when the cache entry is destroyed |
| ipv4-multicast-filtermode | [11791](https://review.haiku-os.org/c/haiku/+/11791) | `8d435047` | ipv4: initialize MulticastGroupInterface filter mode to include |
| udp-deliverdata | [11792](https://review.haiku-os.org/c/haiku/+/11792) | `1ca7d0a6` | udp: free cloned buffer when DeliverData enqueue fails |
| virtio-tx-freelist | [11807](https://review.haiku-os.org/c/haiku/+/11807) | `d42d1ebd` | virtio_net: return TX buffer to free list on queue failure |
| virtio-gpu-free-areas | [11824](https://review.haiku-os.org/c/haiku/+/11824) | | virtio_gpu: delete framebuffer and shared areas in free() |
| ipv4-multicast-if | [11827](https://review.haiku-os.org/c/haiku/+/11827) | `04c75f4b` | ipv4: free IP_MULTICAST_IF address in protocol destructor |
| virtio-block-uninit-dma | [11843](https://review.haiku-os.org/c/haiku/+/11843) | `40f89b3f` | virtio_block: delete DMAResource and IOScheduler in uninit_driver |
| tcp-error-received | [11847](https://review.haiku-os.org/c/haiku/+/11847) | `6c12327e` | tcp: free error buffer when ErrorReceived returns B_OK |
| ipv4-multicast-filter | [11850](https://review.haiku-os.org/c/haiku/+/11850) | `e6ecc742` | ipv4: UnblockSource/DropSSM must remove the source address |
| virtio-gpu-open-shared-area | [11851](https://review.haiku-os.org/c/haiku/+/11851) | `83d859ac` | virtio_gpu: clean up shared area when open fails |
| virtio-net-mutex-uninit | [11858](https://review.haiku-os.org/c/haiku/+/11858) | `1832af68` | virtio_net: destroy TX/RX mutexes if interrupt setup fails |
| icmp-error-reply | [11869](https://review.haiku-os.org/c/haiku/+/11869) | `a4aa8679` | icmp: free error-reply buffer if domain lookup or prepend fails |
| ac-adapter-log | [12047](https://review.haiku-os.org/c/haiku/+/12047) | | power_daemon: log to syslog when the AC adapter is plugged or unplugged |
| aboutsystem-copyright-years | [12024](https://review.haiku-os.org/c/haiku/+/12024) | `ee7ac6ab` | AboutSystem: update FreeBSD and ACPICA copyright years |
| bluetooth-sdp-typos | [12064](https://review.haiku-os.org/c/haiku/+/12064) | `50014019` | bluetooth: fix spelling in SDP client |
| time-error-typos | [12066](https://review.haiku-os.org/c/haiku/+/12066) | `b99074d5` | time: fix spelling in error messages |
| mail-utils-typos | [12067](https://review.haiku-os.org/c/haiku/+/12067) | `f0b22698` | mail_utils: fix spelling in error messages |
| icon-o-matic-typos | [12068](https://review.haiku-os.org/c/haiku/+/12068) | `e7e87385` | icon-o-matic: fix spelling in exception message |

Merged in RenkuOS/Source (not Haiku Gerrit):

| Folder | RenkuOS PR | Merge | Subject |
|---|---|---|---|
| virtio-net-addmulti-user-memcpy | [717](https://github.com/RenkuOS/Source/pull/717) | `affd57c7` | virtio_net: use user_memcpy for multicast add/remove |
| virtio-net-ctrl-timeout | [718](https://github.com/RenkuOS/Source/pull/718) | `b123b828` | virtio_net: timeout control queue commands |
| usb-disk-short-data-stage | [759](https://github.com/RenkuOS/Source/pull/759) | `7d8dfd00` | usb_disk: read the CSW after a short data stage |
| usb-disk-raw-command | [759](https://github.com/RenkuOS/Source/pull/759) | `7d8dfd00` | usb_disk: implement B_RAW_DEVICE_COMMAND |
| usb-disk-read-cd | [759](https://github.com/RenkuOS/Source/pull/759) | `7d8dfd00` | usb_disk: implement B_SCSI_READ_CD |
| usb-disk-series | [759](https://github.com/RenkuOS/Source/pull/759) | `7d8dfd00` | PR description for the three above |
| import-haiku-arp | [771](https://github.com/RenkuOS/Source/pull/771) | `ed9da2c3` | arp: import Haiku 6c10ad5bd4, 2cb66f4e2f, af754c7c26 (+ ledger) |
| arp-queued-send | [765](https://github.com/RenkuOS/Source/pull/765) | `ffd75ce8` | arp: free queued packets the device did not take |
| arp-reply-header | [766](https://github.com/RenkuOS/Source/pull/766) | `01ba9e2f` | arp: write the reply header back into the buffer |
| syslog-message-truncation | [767](https://github.com/RenkuOS/Source/pull/767) | `e3851dac` | libroot: fix syslog truncation stack overflow |
| arp-reject-learn | [769](https://github.com/RenkuOS/Source/pull/769) | `0a874d8c` | arp: lift a temporary reject once the address is learned |
| webpositive-clear-downloads-on-exit | [768](https://github.com/RenkuOS/Source/pull/768) | `330ddfa0` | WebPositive: add an option to remove finished downloads on exit |
| intel-extreme-extra-modes | [703](https://github.com/RenkuOS/Source/pull/703) | `f6455442` | intel_extreme: offer intermediate modes on high-DPI panels |
| arp-announcement-send-fail | [772](https://github.com/RenkuOS/Source/pull/772) | `0b386334` | arp: free the announcement buffer when sending it fails |
| arp-timer-remove-recheck | [778](https://github.com/RenkuOS/Source/pull/778) | `6ca99e5` | arp: don't remove an entry that was updated while its timer |
| acpi-thermal-zone-name | [780](https://github.com/RenkuOS/Source/pull/780) | `29fa9a1` | acpi_thermal: fall back to the ACPI name when _STR is missing |
| webpositive-reload-button | [803](https://github.com/RenkuOS/Source/pull/803) | `6e2a352` | WebPositive: reload button |
| webpositive-history-save | [809](https://github.com/RenkuOS/Source/pull/809) | `083242a` | WebPositive: save browsing history less often and safely |
| webpositive-url-paste-lock | [810](https://github.com/RenkuOS/Source/pull/810) | `7c369db` | WebPositive: keep pasted URL input from being replaced |
| tcp-spawn-abort | [783](https://github.com/RenkuOS/Source/pull/783) | `db14653c` | tcp: abort the spawned child if _Spawn() fails |
| ipv4-fragment-reassemble | [784](https://github.com/RenkuOS/Source/pull/784) | `40b4de98` | ipv4: check fragment ranges in 32 bits; keep buffers on merge |
| udp-unicast-enqueue | [790](https://github.com/RenkuOS/Source/pull/790) | `4495c61c` | udp: queue the incoming buffer itself for unicast delivery |
| fs-shell-fixes | [983](https://github.com/RenkuOS/Source/pull/983) | `c7160596` | fs_shell: fix the atomic_get_and_set() wrapper macro |
| block-cache-test-build | [980](https://github.com/RenkuOS/Source/pull/980) | `f4b2d68d` | tests: make block_cache_test build and pass again |
| network-prefs-gateway-fallback | [794](https://github.com/RenkuOS/Source/pull/794) | `554ffdee` | network: keep the static gateway across interface down/up (with net-server-reapply-gateway) |
| net-server-reapply-gateway | [794](https://github.com/RenkuOS/Source/pull/794) | `554ffdee` | net_server: restore static default route when interface goes up |
| page-writer-fair-quota | [960](https://github.com/RenkuOS/Source/pull/960) | `f7b42c5c` | kernel/vm: modified-page quota: wait only for a fair share of the global quota (with the 1 us write-duration follow-up) |
| nvme-no-apst-quirk | [956](https://github.com/RenkuOS/Source/pull/956) | `6a491474` | nvme_disk: add a quirk to keep APST off on the SK hynix PC300 |
| nvme-firmware-revision | [982](https://github.com/RenkuOS/Source/pull/982) | `89f26d02` | nvme_disk: report the firmware revision |
| nvme-ctrlr-reset-unused-qpairs | [1020](https://github.com/RenkuOS/Source/pull/1020) | `f6a3ea1e` | libnvme: only disable and fail the I/O queue pairs that are in use |
| nvme-timeout-reset | [1020](https://github.com/RenkuOS/Source/pull/1020) | `f6a3ea1e` | nvme_disk: reset the controller when a command times out |
| pch-i2c-bus-recovery | [779](https://github.com/RenkuOS/Source/pull/779) | `fc649f06` | pch_i2c: recover the bus after a timed-out transfer |
| arp-protocol-teardown | [793](https://github.com/RenkuOS/Source/pull/793) | `49198d35` | arp: unregister handlers if init fails; drop entries on uninit |
| import-haiku-ipv4-multicast | [801](https://github.com/RenkuOS/Source/pull/801) | `361919cc` | Upstream Haiku imports: ipv4 multicast (seven commits) |
| headers-x86-fenv-mxcsr | [1091](https://github.com/RenkuOS/Source/pull/1091) | `3ddefe40` | headers: store MXCSR into a 32-bit variable in x86 feclearexcept() |
| jpeg-translator-read-buffer | [1122](https://github.com/RenkuOS/Source/pull/1122) | `13a9e976` | JPEGTranslator: read the input in 64 KB pieces |
| showimage-preload-after-show | [1123](https://github.com/RenkuOS/Source/pull/1123) | `83e8cc7b` | ShowImage: preload the neighbours after the image is shown |
| bfs-log-wrap | [981](https://github.com/RenkuOS/Source/pull/981) | `f6e18c64` | bfs: fix log entries that fill the log or end at its end |
| xhci-physical-fragment | [995](https://github.com/RenkuOS/Source/pull/995) | `f35c36d3` | xhci: keep physical bulk TDs within the current fragment |
| showimage-cache-race | [1118](https://github.com/RenkuOS/Source/pull/1118) | `e07c2f69` | ShowImage: fix use-after-free of a freshly loaded cache entry |
| showimage-mimetype-leak | [1119](https://github.com/RenkuOS/Source/pull/1119) | `3bc9026b` | ShowImage: do not leak a BMimeType for every image shown |
| kernel-file-cache-gap-race | [1085](https://github.com/RenkuOS/Source/pull/1085) | `e0871b16` | file_cache: write the pending gap before waiting for the modified quota |
| vfs-dup-closed-descriptor | [1095](https://github.com/RenkuOS/Source/pull/1095) | `f0779957` | vfs: don't let dup() reopen a descriptor that was closed meanwhile |
| kernel-vm-mlock-wired-range-race | [1096](https://github.com/RenkuOS/Source/pull/1096) | `62520d86` | kernel/vm: don't let unlock_memory_etc() take a range still being wired |
| i2c-hid-extended-irq | [1010](https://github.com/RenkuOS/Source/pull/1010) | `8263f158` | i2c_hid: use a plain interrupt as input-ready line |
| media-encoder-file-kinds | [1163](https://github.com/RenkuOS/Source/pull/1163) | `c156e67f` | media: offer only encoders whose output the file format can hold |
| netaddress-service-port | [1197](https://github.com/RenkuOS/Source/pull/1197) | `69a2c9e4` | libnetapi: use the service's port in host byte order in BNetAddress |
| ipv4-multicast-refs | [802](https://github.com/RenkuOS/Source/pull/802) | `406df628` | ipv4: release multicast interface references outside the groups lock |
| codycam-sftp | [1198](https://github.com/RenkuOS/Source/pull/1198) | `3aed6e55` | CodyCam: fix the SFTP host name and deleting an unused SFTP client |
| pty-open-not-session-leader | [1077](https://github.com/RenkuOS/Source/pull/1077) | `39f13073` | pty: let a process that is not a session leader open a pty follower |
| tty-tcdrain-break | [1078](https://github.com/RenkuOS/Source/pull/1078) | `5aaed4d8` | tty: make tcdrain() not set a break, and tcsendbreak() send one |
| unix-stream-full-send | [1080](https://github.com/RenkuOS/Source/pull/1080) | `27a08a2b` | unix: complete blocking stream sends, and EPIPE after the peer closed |
| udp-sendto-any | [1081](https://github.com/RenkuOS/Source/pull/1081) | `4217f370` | udp: send to INADDR_ANY as to the loopback address |
| showimage-large-images | [1120](https://github.com/RenkuOS/Source/pull/1120) | `3200a822` | ShowImage, JPEGTranslator: open pictures too large for a BBitmap |
| appserver-wide-scale | [1127](https://github.com/RenkuOS/Source/pull/1127) | `c03e7433` | app_server: draw scaled bitmaps wider than 16384 pixels correctly |
| mediaconverter-info-own-file | [1149](https://github.com/RenkuOS/Source/pull/1149) | `2828d380` | MediaConverter: read the file info with a BMediaFile of its own |
| mediaconverter-minor-fixes | [1148](https://github.com/RenkuOS/Source/pull/1148) | `c517caa2` | MediaConverter: small fixes (leaked messages, blocking alerts, file info) |
| mediaconverter-output-name | [1147](https://github.com/RenkuOS/Source/pull/1147) | `1169c1c2` | MediaConverter: keep the extension when making the output name unique |
| tcp-send-autosize | [1079](https://github.com/RenkuOS/Source/pull/1079) | `7bc874b3` | tcp: grow the send buffer with the connection |
| mediaplayer-playlist-readers | [1132](https://github.com/RenkuOS/Source/pull/1132) | `1a62f57e` | MediaPlayer: fix reading m3u and pls playlists |
| mediaplayer-channel-converter | [1133](https://github.com/RenkuOS/Source/pull/1133) | `cdc459ec` | MediaPlayer: fix converting between channel counts |
| mediaplayer-srt-leaks | [1134](https://github.com/RenkuOS/Source/pull/1134) | `631841b3` | MediaPlayer: keep the last SRT subtitle, fix small leaks |
| mediaplayer-video-track-size | [1135](https://github.com/RenkuOS/Source/pull/1135) | `3dd65fb2` | MediaPlayer: fix crashes when switching video tracks |
| mediaconverter-quality-value | [1145](https://github.com/RenkuOS/Source/pull/1145) | `0a943492` | MediaConverter: use the quality slider values |
| mediaconverter-video-quality-label | [1146](https://github.com/RenkuOS/Source/pull/1146) | `72aaba95` | MediaConverter: fix the inverted "Video quality not supported" check |
| ffmpeg-audio-planar | [1154](https://github.com/RenkuOS/Source/pull/1154) | `5897e655` | ffmpeg: convert audio for encoders that take another sample format |
| ffmpeg-codec-header | [1156](https://github.com/RenkuOS/Source/pull/1156) | `5f460447` | media: pass the encoder's codec header data to the writer |
| mediaconverter-convert-errors | [1150](https://github.com/RenkuOS/Source/pull/1150) | `1131c6d3` | MediaConverter: handle failed and cancelled conversions |
| mediaconverter-trim | [1151](https://github.com/RenkuOS/Source/pull/1151) | `64856031` | MediaConverter: apply start/end times to the selected file only |
| ffmpeg-audio-frame-format | [1153](https://github.com/RenkuOS/Source/pull/1153) | `9f084a06` | ffmpeg: set the sample format and channel layout of audio frames to encode |
| media-chunkcache-end | [1158](https://github.com/RenkuOS/Source/pull/1158) | `2c4f6241` | media: return the reader's error when the chunk cache is empty |
| contributors-coldfirex | [1222](https://github.com/RenkuOS/Source/pull/1222) | `1596289d` | Add Alan Shearer to contributors list |
| ffmpeg-encoder-drain | [1157](https://github.com/RenkuOS/Source/pull/1157) | `93e34834` | media: drain the encoder when a track is finished |
| ffmpeg-audio-frame-size | [1160](https://github.com/RenkuOS/Source/pull/1160) | `c9f9a361` | ffmpeg: give the writer the audio encoder's frame size |
| ffmpeg-lossy-audio | [1164](https://github.com/RenkuOS/Source/pull/1164) | `a465c43f` | ffmpeg: offer Vorbis and MP3 encoders, and write MP3 files |
| ffmpeg-video-codec-header | [1165](https://github.com/RenkuOS/Source/pull/1165) | `b2603b75` | ffmpeg: pass video encoders' codec header to the writer too |
| ffmpeg-encoder-threads | [1168](https://github.com/RenkuOS/Source/pull/1168) | `ea96853d` | ffmpeg: encode video with slice threads on all CPUs |
| codycam-settings-window | [1178](https://github.com/RenkuOS/Source/pull/1178) | `ca99cbf9` | CodyCam: fit the video settings window to the controls |
| stylededit-find-window | [1179](https://github.com/RenkuOS/Source/pull/1179) | `243a4f19` | StyledEdit: close the Find and Replace windows with their document |
| stylededit-message-leaks | [1180](https://github.com/RenkuOS/Source/pull/1180) | `c695fe8c` | StyledEdit: fix message leaks and an uninitialized flag |
| expander-gz-rule | [1192](https://github.com/RenkuOS/Source/pull/1192) | `c7defe42` | Expander: expand .gz and .bz2 into the destination folder (from Haiku) |
| udp-receive-buffer | [1040](https://github.com/RenkuOS/Source/pull/1040) | `e79e0768` | udp: default to a 128 KB receive buffer |
| netapi-proxy-route-checks | [1217](https://github.com/RenkuOS/Source/pull/1217) | `fb4aada3` | libnetapi: proxy CONNECT host and route source checks |
| netapi-socketmessenger-io | [1205](https://github.com/RenkuOS/Source/pull/1205) | `7139167e` | libnetapi: make BSocketMessenger work with large messages, several senders and a connected peer |
| netapi-address-bounds | [1206](https://github.com/RenkuOS/Source/pull/1206) | `12f5c6e4` | libnetapi: bound BNetworkAddress lengths |
| netapi-prefix-length | [1207](https://github.com/RenkuOS/Source/pull/1207) | `f510fcaa` | libnetapi: fix IPv6 PrefixLength and link-level operator< |
| netapi-ipv6-brackets | [1208](https://github.com/RenkuOS/Source/pull/1208) | `38da25a0` | libnetapi: accept bracketed IPv6 addresses in the resolver |
| netapi-settings-disabled | [1209](https://github.com/RenkuOS/Source/pull/1209) | `a294c42a` | libnetapi: honour "disabled" for network services |
| codycam-ftp-reply | [1199](https://github.com/RenkuOS/Source/pull/1199) | `1076ec56` | CodyCam: stop reading an FTP reply when the server closes |
| netapi-r5-classes | [1210](https://github.com/RenkuOS/Source/pull/1210) | `cee14460` | libnetapi: fix BNetBuffer, BNetAddress and BNetEndpoint round trips |
| netapi-dns-cache-expiry | [1211](https://github.com/RenkuOS/Source/pull/1211) | `988d6d72` | libbnetapi: NetworkAddressResolver checks for too old cached entries |
| netapi-securesocket-copy | [1212](https://github.com/RenkuOS/Source/pull/1212) | `84444240` | libnetapi: don't share the TLS session in BSecureSocket's copy |
| netapi-wireless-network | [1213](https://github.com/RenkuOS/Source/pull/1213) | `7be99329` | libnetapi: fix wireless_network flags and SSID copies |
| netapi-persistent-network-cookie | [1214](https://github.com/RenkuOS/Source/pull/1214) | `e53c6f37` | libnetapi: advance the cookie in GetNextPersistentNetwork() |
| netapi-abstractsocket-copy | [1215](https://github.com/RenkuOS/Source/pull/1215) | `6bda1fa9` | libnetapi: fix BAbstractSocket's copy constructor |
| netapi-device-scan | [1216](https://github.com/RenkuOS/Source/pull/1216) | `f3139561` | libnetapi: time out BNetworkDevice::Scan() waits |
| netapi-addresstest-size | [1218](https://github.com/RenkuOS/Source/pull/1218) | `db858592` | NetAddressTest: check BNetAddress's R5 size on 32-bit only |
| netapi-socketmessenger-size | [1219](https://github.com/RenkuOS/Source/pull/1219) | `647b2b74` | libnetapi: bound the size of BSocketMessenger messages |
| nvmm-cpuid-hide-crystal | [1223](https://github.com/RenkuOS/Source/pull/1223) | `d360a01e` | nvmm: don't pass the host's crystal clock leaf to VMX guests |
| nvmm-vmobj-map-lock-order | [1224](https://github.com/RenkuOS/Source/pull/1224) | `fefaf4ff` | nvmm: lock the address space before the cache in os_vmobj_map() |
| nvmm-vmspace-destroy-leak | [1225](https://github.com/RenkuOS/Source/pull/1225) | `6d1c2e86` | nvmm: free the guest address space when a machine is destroyed |
| nvmm-fpu-without-xsave | [1226](https://github.com/RenkuOS/Source/pull/1226) | `dacd137b` | nvmm: save the guest FPU with FXSAVE on CPUs without XSAVE |
| nvmm-return-on-signals | [1227](https://github.com/RenkuOS/Source/pull/1227) | `0e4b47a7` | nvmm: Stop executing the guest CPU if signals are pending. |
| expander-output | [1195](https://github.com/RenkuOS/Source/pull/1195) | `ff082ceb` | Expander: read the command's output as fast as it comes |
| xhci-controller-gone | [1043](https://github.com/RenkuOS/Source/pull/1043) | `42310018` | xhci: handle a controller that has left the bus |
| hid-precision-touchpad | [1019](https://github.com/RenkuOS/Source/pull/1019) | `a111f8b7` | hid_shared: add a protocol handler for Precision Touchpads |
| udp-bind-connected | [1039](https://github.com/RenkuOS/Source/pull/1039) | `e07bf4d7` | udp: allow a connected endpoint beside another on the same address |
| tcp-local-throughput | [1041](https://github.com/RenkuOS/Source/pull/1041) | `5d90f2cf` | tcp: fix window update handling, short delayed ACK on local routes |
| libroot-abort-reraise | [1082](https://github.com/RenkuOS/Source/pull/1082) | `1113763b` | libroot: make abort() terminate even when a SIGABRT handler returns |
| kernel-vfs-publish-vnode-cleanup | [1087](https://github.com/RenkuOS/Source/pull/1087) | `a9577c4f` | vfs: fix the cleanup when publish_vnode() fails to create sub vnodes |
| libroot-brk-foreign-area | [1089](https://github.com/RenkuOS/Source/pull/1089) | `9a1c1c60` | libroot: don't let brk() and sbrk() resize other areas |
| vfs-chroot-not-directory | [1093](https://github.com/RenkuOS/Source/pull/1093) | `83b29771` | vfs: chroot() to something that is not a directory fails with ENOTDIR |
| udp-free-multicast | [1114](https://github.com/RenkuOS/Source/pull/1114) | `ee534f0e` | udp: let ipv4 leave a socket's multicast groups when it is freed |
| net-server-dhcp-deadlock | [1130](https://github.com/RenkuOS/Source/pull/1130) | `f376e830` | net_server: do not wait for replies in the DHCP negotiator |
| ffmpeg-decoder-drain | [1159](https://github.com/RenkuOS/Source/pull/1159) | `e245eed6` | ffmpeg: drain the audio decoder at the end of the stream |
| expander-settings | [1193](https://github.com/RenkuOS/Source/pull/1193) | `b0b79a96` | Expander: do not overflow the name buffer reading the settings |
| nvmm-kick-guest-cpus | [1262](https://github.com/RenkuOS/Source/pull/1262) | `e2b1d33e` | nvmm: kick only the CPUs running the guest when its EPT/NPT changes |
| mlock-private-cow | [1273](https://github.com/RenkuOS/Source/pull/1273) | `25d5ad32` | kernel/vm: copy a private mapping's pages before mlock() wires them |
| dano-message-64bit | [1301](https://github.com/RenkuOS/Source/pull/1301) | `d2b9176d` | MessageAdapter: read the 32 bit sizes of the DANO format on 64 bit |
| cstates-mwait-hint | [1264](https://github.com/RenkuOS/Source/pull/1264) | `3fff0745` | x86_cstates: give each C-state its own MWAIT hint |
| burl-userinfo-last-at | [1341](https://github.com/RenkuOS/Source/pull/1341) | `600ba46f` | BUrl: end the user information at the last '@' |
| url-encode-bytes | [1282](https://github.com/RenkuOS/Source/pull/1282) | `6399e7a9` | BUrl: percent-encode every byte as two hex digits |
| codycam-ftp-iac | [1272](https://github.com/RenkuOS/Source/pull/1272) | `61c5b97b` | CodyCam: read Telnet commands in FTP replies byte by byte |
| kernel-cpu-timer-disarmed | [1090](https://github.com/RenkuOS/Source/pull/1090) | `5a7bf092` | kernel: report unarmed CPU-time timers as disarmed |
| kernel-mlock-no-file-wiring | [1088](https://github.com/RenkuOS/Source/pull/1088) | `40022386` | kernel/vm: don't wire a file mapping's pages in mlock() only to fail |
| kernel-fork-tls-user-memcpy | [1086](https://github.com/RenkuOS/Source/pull/1086) | `a13ca26a` | kernel: don't fault on the fork()ed thread's TLS without a handler |
| kernel-vm-unmap-writeback | [1084](https://github.com/RenkuOS/Source/pull/1084) | `4f02a0f3` | kernel/vm: write back only the unmapped area's modified pages |
| netservices2-test-build | [1276](https://github.com/RenkuOS/Source/pull/1276) | `6b12110a` | tests/netservices2: make the malformed framing test build and pass |
| http-referer-strip | [1294](https://github.com/RenkuOS/Source/pull/1294) | `2b335abd` | libnetservices: keep credentials and fragment out of the Referer |
| http-auth-retry-limit | [1293](https://github.com/RenkuOS/Source/pull/1293) | `541d4029` | libnetservices: retry a 401 with credentials only once |
| http-upload-progress | [1292](https://github.com/RenkuOS/Source/pull/1292) | `20985992` | libnetservices: only report upload progress to a listener |
| http-status-line-short | [1291](https://github.com/RenkuOS/Source/pull/1291) | `1583c5ee` | libnetservices: don't read past a status line without a reason phrase |
| ipv4-multicast-if-getsockopt | [1290](https://github.com/RenkuOS/Source/pull/1290) | `eeee1a88` | ipv4: read the IP_MULTICAST_IF address under the groups lock |
| ipv6-multicast-refs | [1286](https://github.com/RenkuOS/Source/pull/1286) | `74e0c373` | ipv6: release multicast interface references outside the groups lock |
| ipv6-leave-busy-interface | [1285](https://github.com/RenkuOS/Source/pull/1285) | `ec1ed58b` | ipv6: let a group be left while its interface goes down |
| libnetservices2-basic-base64 | [1284](https://github.com/RenkuOS/Source/pull/1284) | `9b0c887d` | libnetservices2: use the standard base64 alphabet for Basic auth |
| http-basic-base64 | [1283](https://github.com/RenkuOS/Source/pull/1283) | `9b9834ea` | libnetservices: use the standard base64 alphabet for Basic auth |
| rng-yarrow-hardware-seed | [1288](https://github.com/RenkuOS/Source/pull/1288) | `54f24fa6` | random: seed Yarrow from RDSEED/RDRAND where the CPU has them |
| x86-tlb-context-map-cr3 | [1281](https://github.com/RenkuOS/Source/pull/1281) | `bb787997` | kernel/x86: pass the map's page directory as TLB invalidation context |
| sched-cancel-additional-penalty | [1274](https://github.com/RenkuOS/Source/pull/1274) | `4333548d` | scheduler: clear the additional penalty with the priority penalty |
| nvmm-nested-protect | [1261](https://github.com/RenkuOS/Source/pull/1261) | `a13c850f` | kernel/x86: implement Protect() for the nested paging maps |
| bmessage-validate-field-layout | [1299](https://github.com/RenkuOS/Source/pull/1299) | `34380114` | BMessage: reject flattened messages whose fields overlap |
| bmessage-validate-converted | [1300](https://github.com/RenkuOS/Source/pull/1300) | `e9c5e086` | BMessage: check messages converted from the other formats |
| file-request-special-node | [1302](https://github.com/RenkuOS/Source/pull/1302) | `b18a20d2` | libnetservices: refuse file: URLs to nodes that are not files or folders |
| http-stop-on-error-init | [1303](https://github.com/RenkuOS/Source/pull/1303) | `1bc80340` | libnetservices: initialize the HTTP stop-on-error option |
| libnetservices2-serializer-types | [1304](https://github.com/RenkuOS/Source/pull/1304) | `2577a8d8` | libnetservices2: missing type in HttpSerializer.h |
| bfs-index-enospc | [994](https://github.com/RenkuOS/Source/pull/994) | `733e2090` | bfs: don't commit half updated indices when the disk is full |
| cookie-secure-from-http | [1315](https://github.com/RenkuOS/Source/pull/1315) | `4641666a` | libnetservices: don't let http:// set or overlay Secure cookies |
| cookie-url-match | [1314](https://github.com/RenkuOS/Source/pull/1314) | `02934bff` | libnetservices: only return cookies valid for the URL |
| datagram-lost-wakeup | [1313](https://github.com/RenkuOS/Source/pull/1313) | `06f08b66` | net: wake a datagram reader that has not blocked yet |
| tcp-shutdown-wakes-reader | [1204](https://github.com/RenkuOS/Source/pull/1204) | `33953402` | tcp: wake readers on shutdown(SHUT_RD) |
| netapi-resolver-cache-lru | [1277](https://github.com/RenkuOS/Source/pull/1277) | `845c5dc7` | libnetapi: make the resolver cache really LRU |
| libnetservices2-redirect-limit | [1305](https://github.com/RenkuOS/Source/pull/1305) | `af93e14c` | libnetservices2: count redirects down |
| libnetservices2-result-sem | [1306](https://github.com/RenkuOS/Source/pull/1306) | `8758947e` | libnetservices2: delete the result semaphore with the result |
| kdl-reboot-spin | [1263](https://github.com/RenkuOS/Source/pull/1263) | `879a7353` | kernel/x86: busy-wait after the keyboard controller reset |
| smp-ici-wait-irqs-off | [1275](https://github.com/RenkuOS/Source/pull/1275) | `4389eac6` | kernel/smp: handle own ICIs while out of messages with interrupts off |
| http-transfer-coding | [1333](https://github.com/RenkuOS/Source/pull/1333) | `20a8225a` | libnetservices: read transfer and content codings as lists |
| http-header-size-limit | [1334](https://github.com/RenkuOS/Source/pull/1334) | `348071d9` | libnetservices: limit the size of HTTP response headers |
| data-url-percent-decode | [1335](https://github.com/RenkuOS/Source/pull/1335) | `50f41813` | libnetservices: percent-decode data: URLs |
| http-digest-cnonce | [1336](https://github.com/RenkuOS/Source/pull/1336) | `95d0068d` | libnetservices: make Digest authentication follow the RFCs |
| http-form-parse-index | [1337](https://github.com/RenkuOS/Source/pull/1337) | `4b4758d2` | libnetservices: parse form strings longer than 32767 bytes |
| http-time-formats | [1338](https://github.com/RenkuOS/Source/pull/1338) | `c4e968e2` | libnetservices: write and read HTTP dates in the documented formats |
| gopher-footer-output | [1339](https://github.com/RenkuOS/Source/pull/1339) | `3a78a4a9` | libnetservices: fix the end of Gopher menu pages |
| geolocation-listener | [1340](https://github.com/RenkuOS/Source/pull/1340) | `dd908d10` | libnetservices: wait for geolocation requests with wait_for_thread() |
| burl-port-range | [1342](https://github.com/RenkuOS/Source/pull/1342) | `56769782` | BUrl: refuse ports above 65535 |
| burl-protocol-index | [1343](https://github.com/RenkuOS/Source/pull/1343) | `8f889cdc` | BUrl: check all of a long scheme |
| libnetservices2-field-move | [1307](https://github.com/RenkuOS/Source/pull/1307) | `eeb0f63a` | libnetservices2: keep the value when move-assigning an HTTP field |
| vfs-put-vnode-lockless | [1311](https://github.com/RenkuOS/Source/pull/1311) | `fa221287` | vfs: drop a vnode reference without locks while others remain |
| low-resource-state-lockless | [1312](https://github.com/RenkuOS/Source/pull/1312) | `35408f2a` | kernel: read the low resource state without the lock while it is fresh |
| url-context-auth-origin | [1319](https://github.com/RenkuOS/Source/pull/1319) | `9e2761dc` | libnetservices: keep context authentications per scheme and port |
| url-context-cert-origin | [1320](https://github.com/RenkuOS/Source/pull/1320) | `1653763f` | libnetservices: bind certificate exceptions to the origin |
| libnetservices2-short-body | [1321](https://github.com/RenkuOS/Source/pull/1321) | `ed1c3ad3` | libnetservices2: fail a request whose body is shorter than its size |
| libnetservices2-long-header-lines | [1322](https://github.com/RenkuOS/Source/pull/1322) | `18546eb1` | libnetservices2: allow header lines longer than 8 KiB |
| libnetservices2-empty-field-value | [1323](https://github.com/RenkuOS/Source/pull/1323) | `a0acf2b8` | libnetservices2: accept empty field values and HTAB inside them |
| libnetservices2-cancel-slot | [1325](https://github.com/RenkuOS/Source/pull/1325) | `bc482efa` | libnetservices2: cancel the request that was asked for |
| libnetservices2-read-timeout | [1326](https://github.com/RenkuOS/Source/pull/1326) | `1e15840d` | libnetservices2: time out requests that stop making progress |
| libnetservices2-http-time-locale | [1327](https://github.com/RenkuOS/Source/pull/1327) | `737309b3` | libnetservices2: parse and format HTTP dates in the POSIX locale |
| libnetservices2-url-request-line | [1328](https://github.com/RenkuOS/Source/pull/1328) | `026d5318` | libnetservices2: refuse a URL that would split the request |
| http-url-request-line | [1329](https://github.com/RenkuOS/Source/pull/1329) | `da2cdfff` | libnetservices: do not send a URL that would split the request |
| gopher-html-escape | [1330](https://github.com/RenkuOS/Source/pull/1330) | `d3b7bcb5` | libnetservices: escape gopher menus fully when turning them into HTML |
| url-protocol-hostname-key | [1331](https://github.com/RenkuOS/Source/pull/1331) | `f1cc8fd3` | libnetservices: read the resolved address under the key it is sent with |
| http-form-multipart-escape | [1332](https://github.com/RenkuOS/Source/pull/1332) | `d2c48187` | libnetservices: escape multipart part headers and use a random boundary |
| raw-socket-close-wake | [1360](https://github.com/RenkuOS/Source/pull/1360) | `4133442a` | ipv4, ipv6: wake readers of a raw socket on close, free it later |
| rng-secure-random-sources | [1289](https://github.com/RenkuOS/Source/pull/1289) | `0d93ded8` | kernel: mix real randomness into secure_get_random() |
| expander-output-poll | [1479](https://github.com/RenkuOS/Source/pull/1479) | `d732fa82` | Expander: wait for output with poll(), let the window set the pace |
| launch-amend-init-requirement | [1371](https://github.com/RenkuOS/Source/pull/1371) | `8d200565` | launch_daemon: don't take an amended job's requirements for a cycle |
| registrar-deliver-backlog | [1370](https://github.com/RenkuOS/Source/pull/1370) | `50142d35` | registrar: send a port's queued messages before queuing new ones |
| registrar-headless-shutdown | [1362](https://github.com/RenkuOS/Source/pull/1362) | `4a55aebf` | registrar: don't deadlock on shutdown without app_server |
| cookie-ip-exact-match | [1348](https://github.com/RenkuOS/Source/pull/1348) | `b01a7c51` | libnetservices: match IP address cookie domains exactly |
| libnetservices2-skip-1xx | [1324](https://github.com/RenkuOS/Source/pull/1324) | `8bfd6f1d` | libnetservices2: skip interim 1xx responses |
| cookie-expiration-utc | [1318](https://github.com/RenkuOS/Source/pull/1318) | `5bce3a13` | libnetservices: return cookie expiration dates in UTC |
| cookie-jar-replace-leak | [1317](https://github.com/RenkuOS/Source/pull/1317) | `114d1a78` | libnetservices: free replaced cookies and old cookie lists |
| colorcontrol-archive-layout | [1374](https://github.com/RenkuOS/Source/pull/1374) | `5c01421e` | BColorControl: check what the archive constructor reads |
| file-url-percent-decode | [1372](https://github.com/RenkuOS/Source/pull/1372) | `68582b28` | libnetservices: percent-decode the path of file: URLs |
| cookie-path-match | [1316](https://github.com/RenkuOS/Source/pull/1316) | `8f16f76b` | libnetservices: match a cookie path against the whole request path |
| page-writer-foreign-page | [1525](https://github.com/RenkuOS/Source/pull/1525) | `dd568701` | kernel/vm: page writer must not take pages of another queue |
| kernel-fifo-serialize-readers | [1094](https://github.com/RenkuOS/Source/pull/1094) | `a13a1498` | kernel/fifo: really serialize readers |
| kernel-bitmap-highest-set | [1083](https://github.com/RenkuOS/Source/pull/1083) | `42ef73a3` | kernel/util: fix Bitmap::GetHighestSet() on a bitmap with no bit set |
| vfs-free-vnode-writeback-ref | [1361](https://github.com/RenkuOS/Source/pull/1361) | `3e9fde91` | vfs: lend a vnode a reference while free_vnode() writes it back |
| menu-archive-layout | [1399](https://github.com/RenkuOS/Source/pull/1399) | `e950f162` | BMenu: check the layout and the items an archive gives |
| layouter-weight-sum | [1397](https://github.com/RenkuOS/Source/pull/1397) | `39aac89a` | SimpleLayouter: count unusable weights as 0 |
| spinner-textview-item | [1396](https://github.com/RenkuOS/Source/pull/1396) | `40cd34e5` | BAbstractSpinner: make its archives unarchive |
| layout-items-without-control | [1395](https://github.com/RenkuOS/Source/pull/1395) | `10bf39d6` | Interface Kit: control layout items without their control |
| view-delete-layout-items | [1391](https://github.com/RenkuOS/Source/pull/1391) | `b2e43af6` | BView: delete the layout items of a view that has no parent |
| gridlayout-archive-dimensions | [1390](https://github.com/RenkuOS/Source/pull/1390) | `6fc99678` | BGridLayout: check the item dimensions an archive gives |
| menu-window-cast | [1389](https://github.com/RenkuOS/Source/pull/1389) | `e575b988` | BMenu: check that the window is a menu window |
| layout-archive-items | [1387](https://github.com/RenkuOS/Source/pull/1387) | `605062b7` | BLayout: check the items an archive names before adding them |
| slider-hashmark-count | [1386](https://github.com/RenkuOS/Source/pull/1386) | `de4da408` | BSlider: draw at most one hash mark per pixel |
| channelslider-archive-counts | [1385](https://github.com/RenkuOS/Source/pull/1385) | `b14ffcfd` | BChannelSlider: check the channels an archive gives |
| bmcmenubar-menufield | [1384](https://github.com/RenkuOS/Source/pull/1384) | `e273883c` | _BMCMenuBar_: work without a menu field as parent |
| picture-archive-version | [1383](https://github.com/RenkuOS/Source/pull/1383) | `d980f9de` | BPicture: do not stop the team on an archive of another version |
| textcontrol-archive-text | [1381](https://github.com/RenkuOS/Source/pull/1381) | `49d89b39` | BTextControl: always have a text view after unarchiving |
| view-unarchive-layout | [1379](https://github.com/RenkuOS/Source/pull/1379) | `6f4584c5` | BView: fix unarchiving of shallow archives and of bad child lists |
| app-init-error-message | [1377](https://github.com/RenkuOS/Source/pull/1377) | `f64d4b94` | BApplication: say why the constructor failed, and exit with an error |
| dragger-archive-relation | [1394](https://github.com/RenkuOS/Source/pull/1394) | `f54bd7b7` | BDragger: no target when the parent or child of its relation is missing |
| bitmap-row-size | [1393](https://github.com/RenkuOS/Source/pull/1393) | `841294db` | BBitmap: refuse a row length whose bitmap size does not fit in int32 |
| unarchiver-legacy-archive | [1392](https://github.com/RenkuOS/Source/pull/1392) | `1963a9a5` | BUnarchiver: no debugger() call for an archive without a manager |
| tabview-archive-container | [1382](https://github.com/RenkuOS/Source/pull/1382) | `535b0729` | BTabView: fix unarchiving of tab views |
| unicodechar-bounded-utf8 | [1402](https://github.com/RenkuOS/Source/pull/1402) | `3e7de034` | BUnicodeChar: never read past the end in FromUTF8() |
| texttooltip-archive | [1401](https://github.com/RenkuOS/Source/pull/1401) | `f3932a43` | BTextToolTip: make the text view when unarchiving |
| menuitem-no-label | [1400](https://github.com/RenkuOS/Source/pull/1400) | `1286e97b` | BMenuItem: work without a label |
| tabview-view-owner | [1398](https://github.com/RenkuOS/Source/pull/1398) | `0dfbe172` | Archives: one owner for the views of tabs |
| font-stringwidth-zero | [1426](https://github.com/RenkuOS/Source/pull/1426) | `946612c5` | BFont: set the widths to 0 when app_server cannot measure them |
| spinner-archive-settings | [1424](https://github.com/RenkuOS/Source/pull/1424) | `53bb67a0` | BAbstractSpinner: read the alignment, button style and divider |
| splitview-archive-layout | [1380](https://github.com/RenkuOS/Source/pull/1380) | `4eda1214` | BSplitView: always have a split layout after unarchiving |
| unarchiver-cast-ownership | [1388](https://github.com/RenkuOS/Source/pull/1388) | `8286a8c4` | BUnarchiver: take ownership only of an object of the right type |
| appserver-font-pixel-size | [1427](https://github.com/RenkuOS/Source/pull/1427) | `f9041ddf` | app_server: keep the FreeType pixel size in range |
| hpkg-strings-count | [1428](https://github.com/RenkuOS/Source/pull/1428) | `1c23406d` | package: bound the string count of a package file section |
| hpkg-heap-chunk-count | [1429](https://github.com/RenkuOS/Source/pull/1429) | `b51f6cc1` | package: count heap chunks in 64 bits |
| tcp-reset-unaccepted | [1523](https://github.com/RenkuOS/Source/pull/1523) | `0a6d85d2` | tcp: reset connections that were never accepted |
| stack-push-no-memory | [1533](https://github.com/RenkuOS/Source/pull/1533) | `c14fc710` | Stack: keep the size when Push() has no memory to grow the array |
| libnetservices2-cancel-on-quit | [1536](https://github.com/RenkuOS/Source/pull/1536) | `f54595a9` | libnetservices2: end all requests when a session is deleted |
| libnetservices2-session-failure | [1537](https://github.com/RenkuOS/Source/pull/1537) | `77ec9bff` | libnetservices2: keep the application alive after a session error |
| tcp-close-reference | [1554](https://github.com/RenkuOS/Source/pull/1554) | `51ffab6f` | tcp: release the reference of a closed socket only once |
| nvme-request-double-notify | [1513](https://github.com/RenkuOS/Source/pull/1513) | `c760e254` | nvme_disk: fix two panics after a failed I/O request |
| burl-idna-uts46 | [1347](https://github.com/RenkuOS/Source/pull/1347) | `2a979ef4` | BUrl: convert international host names as browsers do |
| http-chunked-truncated | [1295](https://github.com/RenkuOS/Source/pull/1295) | `543dd22e` | libnetservices: fail a chunked response cut before its last chunk |
| nvmm-user-copy-order | [1234](https://github.com/RenkuOS/Source/pull/1234) | `25eb8a4e` | nvmm: copy to and from user memory in the right direction |
| menufield-archive-menu | [1375](https://github.com/RenkuOS/Source/pull/1375) | `cad5934c` | BMenuField: fix the menu bar of unarchived menu fields |
| picturebutton-archive | [1376](https://github.com/RenkuOS/Source/pull/1376) | `14a24876` | BPictureButton: work without pictures from an archive |
| scsi-periph-rw10-opcode-only | [1616](https://github.com/RenkuOS/Source/pull/1616) | `59a05abd` | scsi_periph: keep 10 byte reads after an LBA out of range |
| net-interface-lock-deadlock | [1529](https://github.com/RenkuOS/Source/pull/1529) | `43bff6c1` | network/stack: don't hold the receive lock while a handler runs |
| vnode-free-discard | [1657](https://github.com/RenkuOS/Source/pull/1657) | `2b56b890` | vfs: free a removed node's pages before the file system removes it |

Fixed in other upstream projects by the maintainer (our PR closed, fix done differently):

| Folder | PR | Upstream commit | Subject |
|---|---|---|---|
| stress-ng-close-fds-heap | [stress-ng 701](https://github.com/ColinIanKing/stress-ng/pull/701) (closed) | `c069afde` | stress-close: allocate fds from the heap and not on the stack |

Move a folder here only after Gerrit status, or the RenkuOS PR, is **merged** (not submitted).
| libnetservices2-redirect-credentials | [1491](https://github.com/RenkuOS/Source/pull/1491) | `81fb6ad1` | libnetservices2: drop credentials on a redirect to another origin |
| registrar-stale-gui-context | [1433](https://github.com/RenkuOS/Source/pull/1433) | `c48a681d` | registrar: don't hang on shutdown after an app_server restart |
| block-cache-failed-read | [1592](https://github.com/RenkuOS/Source/pull/1592) | `ba376159` | block_cache: finish a block's read when it fails, too |
| bfs-journal-replay-races | [1563](https://github.com/RenkuOS/Source/pull/1563) | `a1a13f0d` | bfs: fix journal races that can make replay skip or misread a log entry |
| bfs-inode-alloc-in-use | [1502](https://github.com/RenkuOS/Source/pull/1502) | `fc357564` | bfs: don't give a new inode the ID of a vnode in use |
| sched-mode-root-check | [1297](https://github.com/RenkuOS/Source/pull/1297) | `0aea2e95` | scheduler: only root may change the scheduler mode |
| sched-latency-core-index | [1296](https://github.com/RenkuOS/Source/pull/1296) | `fae5c233` | scheduler: don't pick a negative core in the latency estimate |
| signal-actions-signal-lock | [1366](https://github.com/RenkuOS/Source/pull/1366) | `c30e7572` | kernel/signal: protect signal actions with signal_lock |
| vfs-fd-free-hint | [1403](https://github.com/RenkuOS/Source/pull/1403) | `25cc9934` | vfs: start the search for a free descriptor at the first free slot |
| libroot-user-mutex-release | [1464](https://github.com/RenkuOS/Source/pull/1464) | `592bc5b6` | user mutexes: unlocking releases the mutex, lockers spin briefly |
| libroot-rwlock-reader-fast-path | [1465](https://github.com/RenkuOS/Source/pull/1465) | `223b885b` | libroot: let rw_lock readers in without taking the mutex |
| libroot-user-mutex-contention-test | [1477](https://github.com/RenkuOS/Source/pull/1477) | `f9b00947` | libroot: test contended user mutexes |
| fat-sync-deadlock | [1615](https://github.com/RenkuOS/Source/pull/1615) | `70c71eb1` | fat: sync file data without holding the FAT or the vcache lock |
| page-writer-unwritable-rest | [1593](https://github.com/RenkuOS/Source/pull/1593) | `214b515a` | kernel/vm: page writer rests when it can write nothing |
| nvme-lost-completion | [1678](https://github.com/RenkuOS/Source/pull/1678) | `193b57ad` | nvme_disk: keep ASPM off on the SK hynix PC300, and read a register before giving up on an interrupt |
| nvme-qpair-phys-addr-import | [1759](https://github.com/RenkuOS/Source/pull/1759) | `cc50fe73` | Upstream Haiku import: nvme (f1a3959524) |
| bfs-new-inode-abort | [1656](https://github.com/RenkuOS/Source/pull/1656) | `6a9177bf` | bfs: remove a new inode when its transaction is aborted |
| bfs-log-flush-before-start | [1717](https://github.com/RenkuOS/Source/pull/1717) | `88374a7e` | bfs: flush the drive cache before moving the log start |
| bfs-block-range | [1498](https://github.com/RenkuOS/Source/pull/1498) | `ebf3a61c` | bfs: do not ask the block cache for blocks that are not on the volume |
| bfs-allocated-size | [1499](https://github.com/RenkuOS/Source/pull/1499) | `134164cf` | bfs: check an inode's data stream sizes when reading the inode |
| bfs-inode-small-data | [1500](https://github.com/RenkuOS/Source/pull/1500) | `a3d7a8d0` | bfs: check an inode's small data items when reading the inode |
| bfs-inode-self-run | [1501](https://github.com/RenkuOS/Source/pull/1501) | `348d1192` | bfs: an inode's block_run must name the block it is read from |
| bfs-btree-node-size | [1503](https://github.com/RenkuOS/Source/pull/1503) | `d6f73a41` | bfs: check the B+tree header sizes before using them |
| bfs-btree-duplicates | [1505](https://github.com/RenkuOS/Source/pull/1505) | `fbb4994c` | bfs: check duplicate fragment links before using them |
| bfs-btree-remove-key | [1506](https://github.com/RenkuOS/Source/pull/1506) | `1c7c6019` | bfs: check that a removed B+tree key lies within the node's keys |
| bfs-index-tree | [1507](https://github.com/RenkuOS/Source/pull/1507) | `3c9365de` | bfs: refuse an index that has no B+tree |
| bfs-checkblocks-bound | [1508](https://github.com/RenkuOS/Source/pull/1508) | `a24cb463` | bfs: CheckBlocks() must not read past the allocation groups |
| bfs-treecheck-levels | [1509](https://github.com/RenkuOS/Source/pull/1509) | `6517cdf0` | bfs: limit the B+tree levels TreeCheck allocates for |
| bfs-reserved-repair | [1510](https://github.com/RenkuOS/Source/pull/1510) | `fc90b238` | bfs: reserve only the free blocks when repairing the reserved area |
| bfs-visitor-vnode-refs | [1511](https://github.com/RenkuOS/Source/pull/1511) | `3d191694` | bfs: put on the walker's stack only nodes it holds a reference to |
| bfs-no-trim-during-check | [1532](https://github.com/RenkuOS/Source/pull/1532) | `39cbd84d` | bfs: don't wait for the journal in bfs_put_vnode() during a check |
| bfs-file-map-unaligned | [1492](https://github.com/RenkuOS/Source/pull/1492) | `286b066c` | bfs: don't map a file beyond its last block |
| bfs-double-indirect-port | [1493](https://github.com/RenkuOS/Source/pull/1493) | `42f9f50f` | bfs: keep the blocks of files in the double indirect range |
| bfs-free-cookie-deleted | [1494](https://github.com/RenkuOS/Source/pull/1494) | `87c396cb` | bfs: do not index an inode removed while it was being closed |
| bfs-read-growing-write | [1658](https://github.com/RenkuOS/Source/pull/1658) | `ac61cdcd` | bfs: don't let reads see a file's new blocks before they are filled |
| drivesetup-keyboard | [1786](https://github.com/RenkuOS/Source/pull/1786) | `1fbcc9a6` | DriveSetup: make the partition dialogs work from the keyboard |
| scsi-lun-nonzero | [1613](https://github.com/RenkuOS/Source/pull/1613) | `a0181b6a` | scsi: find and use devices at LUNs other than 0 |
| page-writer-failed-writes | [1774](https://github.com/RenkuOS/Source/pull/1774) | `bd6f484d` | kernel/vm: fail writes when the page writer cannot write anything |
| bfs-init-remove-vnode | [1767](https://github.com/RenkuOS/Source/pull/1767) | `41e3a916` | bfs: don't remove a vnode when creating an inode fails during mkfs |
| bfs-index-stale-entry | [1614](https://github.com/RenkuOS/Source/pull/1614) | `ec531799` | bfs: remove a stale size or last_modified index entry by its value |
| bfs-aborted-remove | [1572](https://github.com/RenkuOS/Source/pull/1572) | `35a7c686` | bfs: undo a failed deletion in the VFS, too |
| bfs-attr-read-gap | [1681](https://github.com/RenkuOS/Source/pull/1681) | `c22684e4` | bfs: let attribute reads wait for a write that grows the attribute |
| bfs-check-report-entry | [1682](https://github.com/RenkuOS/Source/pull/1682) | `d7dcf138` | bfs: report a directory entry that can't be opened under its own name |
| file-cache-short-read | [1711](https://github.com/RenkuOS/Source/pull/1711) | `41eac106` | file_cache: don't return old memory when a file is shortened during a read |
| bfs-small-data-rename | [1710](https://github.com/RenkuOS/Source/pull/1710) | `a17bebde` | bfs: move several attributes out of the inode when one is not enough |
| bfs-index-key-length | [1732](https://github.com/RenkuOS/Source/pull/1732) | `33457097` | bfs: let attributes that are too short for their index be removed |
| ahci-report-failed-io | [1895](https://github.com/RenkuOS/Source/pull/1895) | `354ab1db` | ahci: report failed reads and writes |
| fifo-time-usecs | [1809](https://github.com/RenkuOS/Source/pull/1809) | `fe316a29` | kernel/fs: give FIFOs and pipes the real time |
| io-scheduler-owner-panic | [1768](https://github.com/RenkuOS/Source/pull/1768) | `204fcbb2` | kernel/device_manager: I/O scheduler owner turns, and no panic when an owner has nothing to start (Haiku #14869) |
| vfs-entry-cache-stale-hit | [1738](https://github.com/RenkuOS/Source/pull/1738) | `4cc44575` | vfs: ask the file system when a cached entry's node is gone |
| vfs-fd-position-lock | [1679](https://github.com/RenkuOS/Source/pull/1679) | `1b7b3a80` | kernel/fs: give each write through a shared descriptor its own position |
| block-cache-write-error | [1760](https://github.com/RenkuOS/Source/pull/1760) | `30e17cc2` | block_cache: don't report a stale errno after a short read or write |
| dma-overlong-vec | [1758](https://github.com/RenkuOS/Source/pull/1758) | `f02cdf2c` | kernel/device_manager: count the partial begin against the transfer size |
| vfs-entry-cache-torn-id | [1769](https://github.com/RenkuOS/Source/pull/1769) | `b0b1f4fe` | vfs: read and change a cached entry's node ID in one atomic step |
| vfs-truncate-negative | [1686](https://github.com/RenkuOS/Source/pull/1686) | `8f9103ee` | vfs: reject a negative size in write_stat |
| vfs-notifier-vnode-free | [1875](https://github.com/RenkuOS/Source/pull/1875) | `114697e8` | kernel/fs: do not free a vnode in the I/O notifier |
| vfs-put-fd-race | [1558](https://github.com/RenkuOS/Source/pull/1558) | `1594cecd` | kernel/fs: close disconnected descriptors only once |
| http-auth-same-origin | [1459](https://github.com/RenkuOS/Source/pull/1459) | `39bbd53a` | libnetservices: keep request credentials to the URL's origin |
| vfs-image-io | [1666](https://github.com/RenkuOS/Source/pull/1666) | `6d0f17f4` | kernel/fs: fix stack overflow and deadlock with volumes in image files |
| intel-scaled-modes | [1930](https://github.com/RenkuOS/Source/pull/1930) | `e9177c25` | intel_extreme: list the scaled high-DPI modes when the VBT panel size is a placeholder |
| bfs-create-entry-cache | [1737](https://github.com/RenkuOS/Source/pull/1737) | `748596e5` | bfs: don't cache the ID of a file that wasn't created |
| bfs-visitor-dir-cycle | [1512](https://github.com/RenkuOS/Source/pull/1512) | `c5f84502` | bfs: do not walk a directory twice in FileSystemVisitor |
| bfs-btree-walk-bound | [1504](https://github.com/RenkuOS/Source/pull/1504) | `66b74e07` | bfs: stop B+tree walks that run in a cycle |
| bfs-superblock-check | [1496](https://github.com/RenkuOS/Source/pull/1496) | `48ed0a97` | bfs: check the super block before using its values |
| bfs-abort-used-blocks | [1495](https://github.com/RenkuOS/Source/pull/1495) | `56538c91` | bfs: restore the used block count and the groups on abort |
| tracker-replicants-screen-change | [1948](https://github.com/RenkuOS/Source/pull/1948) | `f3caf701` | Tracker: move desktop replicants back on screen after a mode change |
| agents-cve-sources | [1897](https://github.com/RenkuOS/Source/pull/1897) | `2c357f12` | Agents/security-reviewer: rank kernel bugs by severity and more sources |
| vm-free-page-tables | [1756](https://github.com/RenkuOS/Source/pull/1756) | `1d417e0e` | kernel/vm: free the page tables of an unmapped user area |
| bfs-check-incomplete-repair | [1959](https://github.com/RenkuOS/Source/pull/1959) | `db670ee0` | bfs: don't repair the block bitmap when inodes could not be checked |
| net-timer-heap | [1966](https://github.com/RenkuOS/Source/pull/1966) | `70858934` | net/stack: keep the timers in a pairing heap (airos-works/haiku#121) |
| drivesetup-renkuos-text | [1964](https://github.com/RenkuOS/Source/pull/1964) | `1475bc33` | drivesetup, bfs, installer: say RenkuOS, not Haiku |
| vfs-advisory-lock-split | [1953](https://github.com/RenkuOS/Source/pull/1953) | `607c42c5` | vfs: fix two POSIX byte-range lock bugs |
| block-cache-unused-write-assert | [1933](https://github.com/RenkuOS/Source/pull/1933) | `8c395cb2` | block_cache: do not drop the lock to reuse or free an unused block |
| bfs-short-growing-write | [1852](https://github.com/RenkuOS/Source/pull/1852) | `45083de7` | bfs: don't keep the new size of a growing write that fell short |
| bfs-open-trunc-gaplock | [1788](https://github.com/RenkuOS/Source/pull/1788) | `fa59c361` | bfs: let open(O_TRUNC) wait for the writes in progress |
| file-cache-disable-endless-flush | [1779](https://github.com/RenkuOS/Source/pull/1779) | `656e11cb` | kernel/vm: report that modified pages could not be written |
| bfs-checkfs-incomplete-message | [1979](https://github.com/RenkuOS/Source/pull/1979) | `9b100af6` | bfs: say in checkfs when a check could not be completed |
| libnetwork-getifaddrs-aliases | [1807](https://github.com/RenkuOS/Source/pull/1807) | `f712d77c` | libnetwork: list every address in getifaddrs() |
| net-route-source-address | [1794](https://github.com/RenkuOS/Source/pull/1794) | `d302e2f7` | network/stack: give a route the address on its gateway's subnet |
| net-consumer-before-queue | [1793](https://github.com/RenkuOS/Source/pull/1793) | `82b07605` | network/stack: stop the consumer thread before freeing its queue |
| tunnel-delete-while-open | [1792](https://github.com/RenkuOS/Source/pull/1792) | `9c8c67ce` | tunnel: survive deleting an interface whose device file is open |
| vfs-deselect-disconnected | [1801](https://github.com/RenkuOS/Source/pull/1801) | `7f0eaa24` | vfs: deselect a descriptor when it is disconnected |
| bfs-index-walk-error | [1819](https://github.com/RenkuOS/Source/pull/1819) | `ec216302` | bfs: do not fail an index update when the stale entry walk fails |
| fat-sync-comment | [1773](https://github.com/RenkuOS/Source/pull/1773) | `bac79fed` | fat: say why sync_all_files() drops the cache lock to sync |
| bfs-append-atomic | [1680](https://github.com/RenkuOS/Source/pull/1680) | `ae408cff` | bfs: don't let two O_APPEND writes land at the same end of the file |
| ext2-short-growing-write | [1968](https://github.com/RenkuOS/Source/pull/1968) | `5495c9f8` | ext2: don't keep the new size of a growing write that fell short |
| bfs-check-transaction-done | [2010](https://github.com/RenkuOS/Source/pull/2010) | `f5358ec8` | bfs: check the result of ending a transaction in checkfs |
| port-select-readlock | [2013](https://github.com/RenkuOS/Source/pull/2013) | `6ad8872a` | kernel: poll() and select() no longer write-lock the descriptor table |
| net-no-duplicate-address | [1808](https://github.com/RenkuOS/Source/pull/1808) | `b712b7f2` | network/stack: refuse a second copy of an interface address |
| virtio-scsi-one-request | [1817](https://github.com/RenkuOS/Source/pull/1817) | `f26aa04d` | virtio_scsi: take one request at a time |
| bfs-no-early-block-reuse | [1718](https://github.com/RenkuOS/Source/pull/1718) | `f0ec26a8` | bfs: make fsync() durable, and don't reuse freed blocks too early |
| json-writer-surrogates | [2228](https://github.com/RenkuOS/Source/pull/2228) | `81e24efe` | JsonTextWriter: write characters above U+FFFF as surrogate pairs |
| copyengine-create-mode | [2229](https://github.com/RenkuOS/Source/pull/2229) | `a455222c` | BCopyEngine: create files only readable by their owner |
| tunnel-uninit-delete-sem | [2047](https://github.com/RenkuOS/Source/pull/2047) | `eb7551a8` | tunnel: delete the send queue semaphore when the device goes away |
| atomics-hash-resize-bytes | [2273](https://github.com/RenkuOS/Source/pull/2273) | `8edd2787` | AtomicsHashTable: resize to the number of slots, not of bytes |
| runtime-loader-link-length | [2227](https://github.com/RenkuOS/Source/pull/2227) | `4f8e9546` | runtime_loader: check the length of symlinks to libraries |
| net-route-source-followup | [2048](https://github.com/RenkuOS/Source/pull/2048) | `c398ca9d` | net: skip 0.0.0.0 for route sources, check the gateway on delete |
| fat-zero-fill-old-data | [1772](https://github.com/RenkuOS/Source/pull/1772) | `115aa032` | file_cache, fat: don't leave old disk data in a file that grows |
| vnode-table-no-wait | [2232](https://github.com/RenkuOS/Source/pull/2232) | `68ad8f57` | vfs: don't wait for memory to resize the vnode and mount tables |
| bfs-rename-into-removed | [2281](https://github.com/RenkuOS/Source/pull/2281) | `0b41e8ca` | bfs: do not move a file into a removed directory |
| intel-panel-real-refresh | [1945](https://github.com/RenkuOS/Source/pull/1945) | `e4da59ee` | intel_extreme: report the refresh rate a scaling panel really runs at |
| h2generic-attach-checks | [2212](https://github.com/RenkuOS/Source/pull/2212) | `367bcdc3` | h2generic: check what an adapter describes before using it |
| scsi-autosense-lun | [2136](https://github.com/RenkuOS/Source/pull/2136) | `921b02c0` | scsi: keep the LUN out of REQUEST SENSE for SCSI-3 devices |
| scsi-zero-length-sg | [2145](https://github.com/RenkuOS/Source/pull/2145) | `e3bde29a` | scsi, ata: handle requests without data safely |
| ../ata-audit | [2258](https://github.com/RenkuOS/Source/pull/2258) | `81ad3fc0` | ata: don't enable the interrupt for a cache flush |
| ../ata-audit | [2267](https://github.com/RenkuOS/Source/pull/2267) | `1fb6d24e` | ata: report a device fault as an error |
| ../ata-audit | [2268](https://github.com/RenkuOS/Source/pull/2268) | `e982484a` | ata: fix the byte count limit of large ATAPI PIO transfers |
| bfs-repair-growing-files | [2049](https://github.com/RenkuOS/Source/pull/2049) | `48a0fe48` | bfs: keep blocks the checking thread allocates during a check |
| ../slab-audit | [2181](https://github.com/RenkuOS/Source/pull/2181) | `09f63219` | kernel/slab: set up the maintenance queue before vm_init() uses it |
| ../slab-audit | [2184](https://github.com/RenkuOS/Source/pull/2184) | `a59ce1e1` | kernel/slab: don't wait for memory to shrink a hash table on free |
| ../slab-audit | [2183](https://github.com/RenkuOS/Source/pull/2183) | `a6a425ae` | kernel/slab: balance the memory a slab area reserves and unreserves |
| ../slab-audit | [2182](https://github.com/RenkuOS/Source/pull/2182) | `90ed845e` | kernel/slab: don't lose a cache when its maintenance fails |
| ../slab-audit | [2223](https://github.com/RenkuOS/Source/pull/2223) | `321a23f6` | kernel/slab: end the low memory pass when a cache is deleted |
| ../slab-audit | [2224](https://github.com/RenkuOS/Source/pull/2224) | `fd164f6b` | kernel/slab: wake the maintainer for a cache the low memory pass queues |
| bfs-check-wrong-type-leak | [2073](https://github.com/RenkuOS/Source/pull/2073) | `f57a972c` | bfs: take inodes checkfs removed out of the list when they are deleted |
| ext2-sync-journal | [2375](https://github.com/RenkuOS/Source/pull/2375) | `204dfb91` | ext2: write changes made after a sync |
| ext2-abort-counts-block-groups | [2396](https://github.com/RenkuOS/Source/pull/2396) | `5945644c` | ext2: fix free counts after failed writes and the first use of block groups |
| ext2-inline-extent-checksum | [2334](https://github.com/RenkuOS/Source/pull/2334) | `7d5f9c4e` | ext2: do not overwrite the generation of an inode with a checksum |
| ext2-extent-index-writable | [2335](https://github.com/RenkuOS/Source/pull/2335) | `97583cfd` | ext2: do not lose changes of extent index blocks |
| ext2-extent-length | [2337](https://github.com/RenkuOS/Source/pull/2337) | `0147d5ea` | ext2: store the length of the longest extents correctly |
| bfs-check-removed-index | [2280](https://github.com/RenkuOS/Source/pull/2280) | `71602b96` | bfs: do not go into a removed index when checking |
| block-cache-prefetch-busy | [2287](https://github.com/RenkuOS/Source/pull/2287) | `4fea8cae` | block_cache: don't recycle a block of the same prefetch |
| network-prefs-interface | [2486](https://github.com/RenkuOS/Source/pull/2486) | `0c44339f` | Network preferences: don't lose interface settings and edits |
| dhcp-retry-backoff | [2441](https://github.com/RenkuOS/Source/pull/2441) | `00f624be` | net_server: don't pause DHCP for a minute without an address |
| net-phy-probe-order | [2426](https://github.com/RenkuOS/Source/pull/2426) | `9975f30e` | freebsd_network: let the best probe result win again |
| bfs-check-refresh-groups | [2090](https://github.com/RenkuOS/Source/pull/2090) | `c3dbe154` | bfs: rebuild the allocation groups after checkfs repairs the bitmap |
| ext2-journal-sb-checksum | [2354](https://github.com/RenkuOS/Source/pull/2354) | `00092bb1` | ext2: update the checksum of the journal super block |
| ext2-symlink-60 | [2350](https://github.com/RenkuOS/Source/pull/2350) | `d7cf39bd` | ext2: fix reading symbolic links with 60 bytes |
| ext2-long-names | [2349](https://github.com/RenkuOS/Source/pull/2349) | `0f73e0d4` | ext2: find names that are stored after one with 255 bytes |
| ext2-remove-entry-checksum | [2348](https://github.com/RenkuOS/Source/pull/2348) | `7571c957` | ext2: update the checksum when a directory block gets empty |
| ext2-free-last-group | [2341](https://github.com/RenkuOS/Source/pull/2341) | `8c819055` | ext2: free the last block group of a range completely |
| ext2-extent-join | [2340](https://github.com/RenkuOS/Source/pull/2340) | `e223a573` | ext2: only join extents that are adjacent in the file |
| ext2-hole-length | [2339](https://github.com/RenkuOS/Source/pull/2339) | `8cfde6f8` | ext2: fix the length of holes in fragmented files |
| ext2-file-map-offset | [2338](https://github.com/RenkuOS/Source/pull/2338) | `fd9e6265` | ext2: fix the file map for an offset in the middle of a block |
| bfs-symlink-null-cache | [2230](https://github.com/RenkuOS/Source/pull/2230) | `d10a7949` | bfs: don't panic when a long symlink gets no file cache |
| wifi-rx-buffer-low-memory | [2413](https://github.com/RenkuOS/Source/pull/2413) | `0520ce68` | iaxwifi200, idualwifi7260: don't panic when a receive buffer can't be mapped |
| bfs-put-vnode-journal-wait | [2249](https://github.com/RenkuOS/Source/pull/2249) | `5abe5693` | vfs: free vnodes in a thread of its own when memory is low |
| bfs-attr-write-lock | [2458](https://github.com/RenkuOS/Source/pull/2458) | `a4f22add` | bfs: don't write an inode's data while the transaction has it locked |
| network-prefs-ifrevert | [2538](https://github.com/RenkuOS/Source/pull/2538) | `a7ddfa37` | Network preferences: fix Revert for IPv4 and IPv6 |
| network-prefs-names | [2479](https://github.com/RenkuOS/Source/pull/2479) | `6da37a27` | Network preferences: keep copies of names that are freed |
| stress-ng-early-exit | [2050](https://github.com/RenkuOS/Source/pull/2050) | `8eda168d` | kernel/fifo: don't report a hang-up to a reader before any writer came |
| debugger-team-deleted-lost | [2130](https://github.com/RenkuOS/Source/pull/2130) | `ed13035c` | kernel/debug: don't drop a team's deleted message on a full port |

| bfs-check-pending-frees | [2226](https://github.com/RenkuOS/Source/pull/2226) | `3cb3fa6f` | bfs: fix the number of blocks checkfs says could be freed |
| net-server-disabled | [2562](https://github.com/RenkuOS/Source/pull/2562) | `121518c8` | net_server: leave disabled interfaces down |
| ntfs-user-buffer-io | [2403](https://github.com/RenkuOS/Source/pull/2403) | `074bc62e` | ntfs: fix a panic with low memory and lost data over 4 GiB on 32 bit |
| squashfs-user-buffer | [2404](https://github.com/RenkuOS/Source/pull/2404) | `ea433a05` | squashfs: fix a panic with low memory and wrong data over 4 GiB on 32 bit |
| fat-null-file-cache | [2563](https://github.com/RenkuOS/Source/pull/2563) | `4c0121a7` | fat: no panic when a file cache can't be created |
| network-prefs-hostname | [2561](https://github.com/RenkuOS/Source/pull/2561) | `1c39f8dd` | Network preferences: check the hostname, and support Revert |
| network-prefs-revert | [2529](https://github.com/RenkuOS/Source/pull/2529) | `72fde7bc` | Network preferences: keep the settings of services that are turned off |
| usb-ecm-link-state | [2393](https://github.com/RenkuOS/Source/pull/2393) | `a98cb382` | usb_ecm: report the real link state and run at gigabit speed |
| dhcp-deleted-address | [2591](https://github.com/RenkuOS/Source/pull/2591) | `1020c69c` | net_server: DHCP: work again after the address was deleted |
| bfs-split-log-contents | [2543](https://github.com/RenkuOS/Source/pull/2543) | `4e3b7092` | bfs: keep later changes out of a split log entry |
| fat-extendfile-flush-deadlock | [2056](https://github.com/RenkuOS/Source/pull/2056) | `510e2e17` | fat: no panic or deadlock in vn_fsync_buf() under low memory |
| kernel-elf-load-page-fault | [2382](https://github.com/RenkuOS/Source/pull/2382) | `17b7bfa1` | kernel/elf: don't crash when a program can't be loaded |
| ntfs-rename-existing | [2383](https://github.com/RenkuOS/Source/pull/2383) | `5e26d399` | ntfs: don't open a file twice when it is removed |
| bfs-attr-partial-write | [2527](https://github.com/RenkuOS/Source/pull/2527) | `e981cd17` | bfs: keep the rest of an attribute that is written in pieces |
| bfs-attr-open-type | [2566](https://github.com/RenkuOS/Source/pull/2566) | `1389a427` | bfs: keep the type of an attribute that is opened for writing |
| ddm-delete-mounted-partition | [2567](https://github.com/RenkuOS/Source/pull/2567) | `939b555f` | kernel/disk_device_manager: don't delete mounted partitions |
