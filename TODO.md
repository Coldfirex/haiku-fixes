# Open work not started yet

Only work nobody has started yet. Once work starts on an item (investigation, fix, PR), move its section to
IN-PROGRESS.md. Finished work is in merged/; submitted PRs are in submitted/README.md.

## App audits: leftovers (app-audits/README.md)
- Minor code-reading findings listed in app-audits/README.md (StyledEdit, Expander, CodyCam). Not started.

## Haiku tickets to look at (added 2026-12-10, user request)
#18139 https://dev.haiku-os.org/ticket/18139
#18165 https://dev.haiku-os.org/ticket/18165
#7995  https://dev.haiku-os.org/ticket/7995
#16635 https://dev.haiku-os.org/ticket/16635
#13411 https://dev.haiku-os.org/ticket/13411
#16319 https://dev.haiku-os.org/ticket/16319
#17231 https://dev.haiku-os.org/ticket/17231 "DriveSetup: Ability to use keyboard only to install" (added 2026-12-11)
Not yet read: dev.haiku-os.org blocks automated fetches (Anubis bot check), so read each in a browser when
picking it up. For each: check whether RenkuOS has the bug and whether Haiku has fixed it since.

## Fuzz the most important parts of the system (requested 2026-12-10)
Why: the libnetapi fuzzer (hf/libnetapi-audit/stress/fuzz.cpp) found a bounds gap in a fix that every targeted
test passed (gcc2, seed 7, iteration 25753). Same method elsewhere, highest exposure first: code that parses
data from files, the network or other apps. One harness per target, seeded and reproducible (log the seed and
the failing input), guarded heap (LD_PRELOAD=libroot_debug.so MALLOC_DEBUG=g) for userland, timeouts for hangs,
crash inputs kept as regression cases. Run on x86_64 AND VM 109 (gcc2 + x86 secondary). Each bug found goes the
normal way: own small fix, completeness review, REVIEW.md, upstream Haiku check, tests in STATUS.
Started targets (BMessage, BArchivable, .hpkg/.hpkr, BFS images) are in IN-PROGRESS.md.
Not started, in priority order (proposal):
 3. Kernel file systems from disk images other than BFS: FAT, ext2, ISO9660/UDF, NTFS; plus attribute/index/
    query parsing. Crafted image mounted on a scratch VM/USB, never a boot disk. Kernel crashes: VM 108/109
    snapshots, KDL output captured.
 4. Syscalls and ioctls: random arguments from an unprivileged team (fds, ioctl codes, sizes, user pointers),
    starting with network sockets, /dev/misc and the tty layer.
 5. Network stack: malformed IPv4/IPv6/TCP/UDP/ICMP packets (raw sockets from VM 101, packetdrill-style), DHCP
    and DNS replies (net_server, resolver), ARP/NDP.
 6. Media: ffmpeg extractor/decoder add-ons and Translators (PNG, JPEG, GIF, BMP, TIFF, WebP...) via
    BTranslationUtils and BMediaFile; ties in with the media test plan corpus (media-test-coverage.md).
 7. runtime_loader ELF parsing (crafted executables/libraries), resource files (BResources), fonts (FreeType
    via app_server: crash takes down the desktop, so VM only).
 8. Text formats: driver_settings, BUrl, network/services settings, Terminal escape sequences, Expander archives.
 9. Kernel NFSv4 client (src/add-ons/kernel/file_systems/nfs4): crafted server replies (RPC/XDR decoding,
    attribute lists, string and opaque lengths, readdir entries) from a fake NFS server on VM 101; kernel code
    parsing remote input, like FreeBSD CVE-2026-4747 (RPCSEC_GSS stack overflow, remote kernel RCE). Added
    2026-12-14 (user request).
10. HTTP response parsing in libnetservices/libnetservices2 (status line, headers, chunked encoding, content
    length, redirects, cookies, decompression) from a malicious server; the services-kit audit read and tested
    it (#1295, #1334) but never fuzzed it. Added 2026-12-14 (user request).
Tools: own harnesses like fuzz.cpp first (gcc2-buildable); check whether a coverage-guided fuzzer (libFuzzer/AFL++
with sanitizers) builds for x86_64 RenkuOS for targets 1, 2, 6 and 8, or run those parsers on Linux via the
host build tools where they compile there (hpkg, BMessage format, driver_settings).

## NVMM: follow-ups (nvmm-audit/README.md, performance.md; #1234 nvmm-user-copy-order merged 2026-12-17)
Not for submission alone: nvmm-ept-flush-reset (correct, no measurable effect).
Submitted: #1261 nvmm-nested-protect (move to merged/ when merged).
#1234 review (12akakor, 2026-12-12): nvmm_control_hook() passes the caller's data pointer to user_memcpy() without
IS_USER_ADDRESS() too (pre-existing). Separate PR, now possible: #1234 merged (it adds the check to os_copy_from/to_user).
Unexplained: 4-vCPU Alpine fork 1.3 s on the Dec 8 nightly kernel (2027-18) vs 0.45 s on the LAB kernel. That
"2027-18 + U" run almost surely used the stock packaged driver (U panics on that kernel; README "driver
overrides"), so compare stock driver vs U on matching kernels before hunting a kernel change.
Later (performance.md): x86_cstates latency-aware state choice (core; 56 us -> 5.5 us wakeups when blocked);
runtime_loader __tls_get_addr fast path (8.6 ns extra per access); nvmm_vcpu_stop() (NetBSD libnvmm v2; QEMU still signals,
but a kick can no longer be lost: s3 fix, IPI latency); 2 MB EPT pages; BFS small-append
cost (2.7 us). Robustness PR from the code-read list in README (unchecked allocations, new/free mismatch, etc.).
From kvm-unit-tests (README "Second round"): libnvmm emulator has no ADD (a guest ADD on device memory aborts
QEMU); unknown MSRs read 0 instead of #GP; s3 test fails because libnvmm is v1 (no nvmm_vcpu_stop): QEMU re-enters
the guest after a stop request (README).
Tools kept: nvmm-audit/test/dfly-port (calc-vm, toyvirt, smallkern), cpuidmask.c, kut.sh (kvm-unit-tests runner).
Laptop: qemu 8.2.2 left installed; ~/nvmm workspace kept (kvm-unit-tests in ~/nvmm/kut, demo port in ~/nvmm/dfly).
VM 108 also has the ~/nvmm test kit.

## libnetapi audit: leftovers (libnetapi-audit/README.md)
- Audit items 8 and 10: on hold (user's choice, 2026-12-11).
- About 15 code-read findings in the README, not started.

## BUrl and Services Kit audit (services-kit-audit/README.md, started 2026-12-12)

- Optional, only if the user or a reviewer asks: follow-up PR so BUrl(const BPath&) encodes its
  path (only that constructor, not the general encode flag; B3 stays closed). Offered in the
  #1372 reply. Callers: WebPositive BrowserApp.cpp:512, BrowserWindow.cpp:1009.

## Media Kit (ffmpeg add-on): encoder leftovers
Background: mediaconverter-audit/results/aenc-matrix.txt, mediaconverter-audit/trac-checks.md.
- One avcodec_receive_packet() per sent frame: no encoder offered returns more than one packet per frame, so
  harmless today.
- The writer offers FLAC for dv/mpg muxers that reject it; avformat_query_codec() returns "unknown" for
  dv/mpeg/ogg, so filtering needs a per-muxer table or a writer query in the plugin API. The error shows at the
  first write.
- Opus (needs resampling to 48 kHz) and MP3 in AVI are not offered (Trac #9616 leftovers).
- Trac #14330 (two tracks after changing the output format): not reproduced; ask the reporter for a sample.
- Trac #11657 (b): MediaConverter converts one file at a time; parallel files (4 parallel encodes gave ~3.4x
  throughput on the laptop); also possible: threaded color conversion (sws).

## Headless boot (boot to a command line): what is left (user request, saved 2026-12-13)

Merged: #1362 (registrar shutdown deadlock without app_server), #1371 (launch_daemon drops a job
amended by settings/launch). #1377 (BApplication says why it failed and exits 1) is merged. Today headless works with a
/boot/system/settings/user_launch/ override that disables x-vnd.Haiku-app_server, x-vnd.Be-TRAK, x-vnd.Be-TSKB,
x-vnd.Be-POST and launches /system/bin/consoled (notes: memory renkuos-headless-boot; scripts in
submitted/registrar-headless-shutdown/).
- Console-only boot option: a supported switch instead of the override file, e.g. a boot menu / kernel option
  (launch_daemon already reads safemode settings; a "headless" or "console" condition, plus a target that
  starts consoled instead of the app_server and the desktop).
- Login prompt on the serial port: a getty-like service for /dev/ports/pc_serial0 so a VM or server without a
  screen can be used (consoled only drives /dev/console).
- consoled keyboard hotplug: it finds keyboards once at start (KB_SET_DEBUG_READER), so one plugged in later
  never works; also check its keyboard list linking with 3 or more keyboards (looked wrong when read).
- Tools that need no app_server: hey, clipboard, version and setvolume construct a plain BApplication, which
  always connects to the app_server, so headless they now fail with a message (#1377) instead of working.
  Per tool: no BApplication where none is needed (version), or a BApplication without the GUI context.

## MediaPlayer: handle videos with different resolutions gracefully (Haiku #20456)

https://dev.haiku-os.org/ticket/20456 (added 2026-12-13, user request). Only the resolution part is
open: the user says the crash part is already fixed (probably RenkuOS #1135,
merged/mediaplayer-video-track-size, which stops the crashes by clipping frames to the old buffer size).
Still to do: when the video size changes (another video track, a cover image, or a stream whose size
changes mid-file), reconnect the nodes / reallocate the buffers at the new size and resize the window,
instead of showing a clipped or black-padded picture. #1135 left this as a TODO. Ticket text not read
yet (Anubis blocks automated fetches): read it in a browser first and check whether Haiku has fixed it
since. Related: the next item (second video stream not shown) and the green2.mkv / cover-image test files
in mediaplayer-audit/STATUS.

## MediaPlayer: a second video stream is selected but not shown

Seen 2026-12-09 on the laptop, RenkuOS main 4fc9da25f (stock MediaPlayer and with the
mediaplayer-video-track-size fix). green2.mkv: stream 0 320x240 testsrc, stream 1 640x480 green
(made with ffmpeg on VM 101, recipe in mediaplayer-audit/STATUS). Video > Track 2 (mpsend 10001):
the log shows a new MediaTrackVideoSupplier (_SwitchFormat), but the picture keeps showing stream 0.
Not investigated: BMediaTrack index vs. stream mapping in the ffmpeg reader, or the producer/proxy
keeping the old supplier's frames. Needed to runtime-test the decoded path of the track-size fix.

## net_server: no address at boot, one CPU at 100%

Seen once on 2026-11-30 on the VM with the udp-unicast-enqueue overlay.
DHCP_OFFER and DHCP_ACK were received, then "DHCP status = Bad port ID",
a retry, and net_server spun. Restarting net_server 10 times did not
reproduce it. Probably not the DHCP deadlock (#1130): that one leaves the
threads waiting, not spinning. Not investigated (on request).

## HaikuWebKit: synchronous XMLHttpRequest can freeze WebPositive for good

Found 2026-12-01 on the VM (haikuwebkit 1.10.0-2) with
https://mmatechnical.com/download-test-files/ open: the page loads, then a
script timer sends a synchronous XHR and WebPositive stops responding
(cannot navigate or quit; kill -9 needed). Backtrace of the app thread,
which is WebKit's main thread:

    BApplication::Run -> RunLoop timer -> DOMTimer::fired -> JS
    -> XMLHttpRequest::send -> ThreadableLoader::loadResourceSynchronously
    -> FrameLoader::loadResourceSynchronously
    -> ResourceHandle::platformLoadResourceSynchronously
    -> ParkingLot / pthread_cond_wait   (never returns)

The window thread is idle in its looper and curlThread is idle in
curl_multi_poll, so the request is not in progress. The wait is the loop in
Source/WebCore/platform/network/curl/ResourceHandleCurl.cpp:
`do { waitForMessage(); task(); } while (!killed && !cancelledOrClientless)`,
with no timeout. Something the request needs is probably queued for the
main thread (which is the one waiting) instead of the synchronous client's
message queue. Not WebPositive and not related to webpositive-reload-button.
Not investigated further. Fix would be a HaikuWebKit patch (RenkuOSPorts).

## WebPositive: crash on quit with media or workers running (HaikuWebKit)

Seen 2026-12-01 on the Proxmox VM, WebPositive from webpositive-history-save
(not caused by it: no WebPositive frames). Report:
`~/Desktop/WebPositive-6582-debug-01-12-2026-11-39-02.report` on the VM.

Main thread already in `_kern_exit_team` (main() returned, static
destructors ran). Still running, and crashing on freed library state:

- "WebCore: Worker": DOMTimer -> JSC GC -> RunLoop::TimerBase::start ->
  BBlockCache::Get -> pthread_mutex_lock (segment violation)
- "HTML5 Audio control": SoundPlayNode::FillNextBuffer ->
  BBufferGroup::RequestBuffer -> SharedBufferList::Lock (segment violation)
- "BUrlProtocol.HTTP": unsymbolized (segment violation)

About 30 media threads (video decoders, H.264, audio control) were still
alive although every window and tab had been closed. HaikuWebKit should
stop workers, media players and network threads in page teardown or
BWebPage::ShutdownOnce(). Not yet checked whether stock crashes the same
way (likely: page with video or a worker open, then quit).

## WebPositive: memory grows about 570 MiB a minute on en.wikipedia.org/wiki/BeOS (Haiku #20504)
Checked 2026-12-21 at the user's request: REPRODUCED on RenkuOS (VM 108, x86_64 nightly hrev60072+3365 built
2026-12-19, HaikuWebKit 1.10.0-2, saved session moved aside so only that page opened). WebPositive went from
143 MiB to 1857 MiB in 3 minutes with the page idle (about 9.5 MiB/s), all of it in the malloc "heap" area;
the main thread (WebCore runs there) used 86 s of CPU in those 3 minutes. Cause not looked into (HaikuWebKit,
not in this tree). Not checked: other pages, or JavaScript off.
Same day, Haiku #20478 (MediaPlayer crash on quit under LD_PRELOAD=libroot_debug.so MALLOC_DEBUG=g):
NOT reproduced on RenkuOS 3365, 12 runs (wav, AAC mkv, FLAC mkv; quit while playing, paused, and after
the end; HDA audio output). RenkuOS has about 20 Media Kit fixes Haiku lacks; the ticket's crash reports
were not available to compare.

## WebPositive: saved logins wiped by a second launch or any quit

CredentialsStorage.cpp: both static instances save in their destructor
without checking fPersistent or fSettingsLoaded. A process that never
needed a login (normal quit with no auth prompt, or a second launch that
only forwards its arguments) writes an empty CredentialsStorage; the
session-only instance also writes "don't remember" logins to the same
file first. Seen 2026-12-01: the file was rewritten as an empty BMessage
by a forwarding second launch. Fix: save only from the persistent
instance, only if loaded and changed (same as webpositive-history-save).

## WebPositive: history order is undefined

BrowsingHistoryItem::operator< is `date < || url <` (not a strict weak
ordering) and _AddItem inserts at the last index where item < existing,
so the list order is arbitrary. Anything that assumes it is sorted (the
old autocomplete grouping) is unreliable. Left alone in
webpositive-history-save.

## IPv6 multicast (found 2026-12-08 during PR 802 v2 review; re-scoped 2026-12-12)
Already done by others: janos-szenfner on main (dce7d495f0 ref leak, baa5890da2 template sync incl. ClearStates in
the destructor, b46e1f100c) and open PR #1183 (deliver_multicast socket refs, IPv4+IPv6 = the close-while-joined
use-after-free). Open janos PRs in the same file: #1194 (RFC 3678 joins), #1129 (MCAST_* option size).
- NEW (2026-12-12): virtio_net reopen hang: after ifconfig --delete freed the interface, the re-add hung in the
  virtio device reopen (no MSI-X line, syslog stops, no panic), 1 of ~22 reopens on VM 108 under an IPv6 flood.
  ipv6-leave-busy-interface/results-vm108.txt (4-L). Not started; needs a KDL look (bt of ifconfig) next time.
  2026-12-15, VM 109 (32-bit), stock and with net-receive-lock-order: after `ifconfig --delete /dev/net/virtio/0`
  the re-add fails every time ("Could not add interface: General system error", 15 tries in 15 s), with and
  without traffic: 9 of 9 runs with that fix, 8 of 8 readable runs without. Needs a reboot. Not a hang, no lock
  waiters in KDL. submitted/net-interface-lock-deadlock/readd.sh. Cause not looked for.
- IP_MULTICAST_IF / IPV6_MULTICAST_IF (2026-12-12): IPv4 getsockopt = PR #1290 (submitted/ipv4-multicast-if-getsockopt/);
  IPv4 send = #1112 (idumych), IPv6 = issue #1142 (wait for #1112). Original note: setsockopt deletes protocol->multicast_address while
  the send path (ipv4_send_routed_data / ipv6 send) reads it without any lock -> use-after-free if a send races
  the option change on the same socket. IPv4 takes sMulticastGroupsLock in setsockopt only, which protects
  nothing. Both stacks; not started. Check first whether the socket layer serializes send vs setsockopt.

## Interface not freed under a multicast flood (no multicast sockets)
- 1 of 4 flood-only runs on main (VM 108, 2026-12-08): removed virtio interface never torn down, re-add fails
  "General system error", network lost. Not group references. Investigate later (buffers holding
  interface_address refs?).
- Clue (C5/F2/B6 syslogs): failing runs log exactly one 'virtio_net: acquire_sem(rxDone) failed (Bad semaphore ID)'
  (device closed) and then no teardown; later deletes have no effect, joins keep working. Removal gets stuck after
  the device close. Next: Alt+SysRq+D via Proxmox sendkey + vga=std screenshot (snap108.sh) for thread backtraces.

## DriveSetup: full control with the keyboard only (user request, 2026-12-21)
The dialogs are fixed by #1786 (submitted/drivesetup-keyboard: no focus on open, Escape in a pop-up
cancelled the dialog, slider arrow keys, size label). Left, from the same keyboard walk-through:
- First Down in the disk list selects row 2, not row 1 (BColumnListView focus row; shared library,
  so its own change). On VM 109 this put Initialize on the boot disk (stopped safely).
- After Create the list has no selection; the next Down starts from the top.
- The RenkuOS-only alert "Set this disk up for booting Haiku?" (MainWindow.cpp, from #133) says Haiku.
- No key for the list context menu (its items are all in the Partition menu, so nothing is lost).

## ShowImage: possible speed-ups (measured 2026-12-09, laptop i7-7700HQ, libjpeg-turbo 3.1.4.1, files in cache)
- Cold open: 2 MP 0.1 s, 12 MP 0.27 s, 48 MP 0.8 s. App start ~50 ms; JPEG decode is most of it (~100 Mpx/s,
  single thread, SIMD active); ShowImage's own window work ~4 ms; first draw 15/38/78 ms (2/12/48 MP).
- Next image: <= 50 ms when preloaded; stepping faster than one decode per picture waits for the decode (by design).
- Possible improvements, none done:
  - JPEGTranslator: ask libjpeg-turbo for BGRX directly instead of RGB + own conversion (translate is 10-13% slower
    than raw libjpeg; raw BGRA output costs ~3%).
  - First draw of a new big bitmap: app_server's first touch of the memory (2nd draw ~4 ms). Kernel soft-fault cost
    per page; a fault-around (map neighbouring resident pages) would help every app. Needs its own investigation.
  - Decode at screen size first (bitmap:maxPixels from the large-images PR): only ~25-35% faster, entropy decoding
    dominates. EXIF thumbnail as instant preview would be the bigger win for huge photos.
  - Unexplained: ~1 in 10 48 MP decodes inside ShowImage take 2x (1.3 s); not seen in a standalone decode loop.
- Not measured: cold disk cache, other formats (PNG/WebP/...), slower machines. Tickets #12205/#11968 not read
  (dev.haiku-os.org blocks automated fetches).

## ShowImage: load errors show only strerror() (noted 2026-12-09, user request)
- ShowImageWindow::_LoadError shows strerror_l(status) alone: "Invalid argument" for a missing file or a too-large
  picture, no file name. Map the common codes (entry not found, no translator/unsupported, B_NO_MEMORY/too large,
  I/O error, permission) to clear messages with the file name; keep strerror as fallback. Localized strings.

## Post-quantum cryptography support (user request, 2026-12-12)
First-pass review done: pqc-review/STATUS (TLS already hybrid X25519MLKEM768 on x86_64/x86_gcc2/arm64; SSH PQ
on x86_64). Open work, in order:
- riscv64: openssl3 3.0.14 -> >= 3.5.
- Package/repo signing: Haiku repos are minisign-signed (Ed25519) but pkgman never verifies; RenkuOS repos unsigned.
  Step 1 verify repo.minisig in the package kit (OpenSSL can do it, see pqc-review), step 2 add a hybrid
  ML-DSA signature. SAVED FOR LATER (user 2026-12-12: "no, save for later"); plan in pqc-review/STATUS.

## Kernel RNG (found by the PQC session 2026-12-12; kernel area = nvmm-audit session)
Left: (3) Yarrow -> ChaCha20: SAVED FOR LATER (user 2026-12-12). (1) and (2) merged as #1288 and #1289.
Details: pqc-review/STATUS ("RNG note"); evidence in kernel-rng/.

## Performance and scaling audit: open items (perf-audit/README.md)
- F19 page allocator: thread page faults collapse (VM 109 pagechurn threads 479k -> 35k pages/s); measure on the 8-core laptop (bench/pagechurn.c), then decide on a per-CPU free-page cache.
- F24 follow-up: registrar timer_thread cost per message (BList::IndexOf over all runners, EventQueue memmove per firing); limits 1000 runners x 10 ms even with #1370.
- F25 (nice-19 hogs slow program start 15x): decided 2026-12-13 to record only (floor fix starves niced threads; #1274 does not cover it). When #978 or #1105 merges, rerun the shell-loop + forklat test with two nice-19 cspin (results/vm108-f25-sched-kernels.txt).

## MediaPlayer: feature gaps vs VLC / mpv (saved 2026-12-14, user request)

List in mediaplayer-audit/feature-gaps.md. Next step: check each against RenkuOS PRs and upstream Haiku,
then rank (speed control in the UI looks easiest; hardware decoding the biggest).

## t15585 lead: stress-ng filerace/revio stall stock BFS (from nvmm-audit)
2026-12-14, reported by nvmm-audit (alan-be): on stock bfs, stress-ng
--filerace 2 / --revio 2 (30 s, on /boot/home) stall VM 108 and VM 109:
no KDL, ssh and I/O gone for minutes, checkfs afterwards not done in
15 min. Logs: alan-be's session scratchpad bfsk/soak-108-stock and
soak-109-stock. Next: reproduce on VM 108 under a snapshot, take
thread stacks (bt of the blocked threads, journal and block cache
state) during the stall; check whether it is the journal-full wait.

## HaikuBench: changes to make it work better on RenkuOS (saved 2026-12-14, user: revisit later)
https://github.com/atomozero/HaikuBench (main, last push 2026-08-04; author atomozero, who also wrote RenkuOS's
intel_cpu_thermal). Runs on RenkuOS as is; read only, not built or run. Nothing posted upstream yet: an issue or PR
there is public under the user's account, so ask first.
 1. OS shown as Haiku: GetHaikuVersion() uses uname(), whose sysname RenkuOS libroot hard-codes to "Haiku", so
    exports say "Haiku hrev60072+2732 ..." and mix with Haiku on leaderboards. Read /boot/system/data/renkuos/build
    (build/jam/RenkuOSRules; AboutSystem reads it) and report "RenkuOS build N (hrev...)" + a distro JSON field.
 2. Temperature only from /dev/power/acpi_thermal/0..7 (MainWindow, TempOverlay, StatsCollector, Bench2DWindow),
    zone 0 labelled CPU and 1 GPU. Also read power/intel_cpu_thermal (RenkuOS only), pch_thermal, amd_thermal (same
    "Current Temperature:" text) and label by driver.
 3. "Syscall overhead" times system_time(), which on x86 does not enter the kernel: use a real syscall.
 4. No pthread_mutex/rwlock contention test, so RenkuOS's #1464/#1465 lock work cannot show; add one.
 OK as is: accelerant list matches RenkuOS (virtio_gpu.accelerant etc.); recipe builds x86 secondary on gcc2.
 Minor: Machine ID (CPU|cores|RAM) collides for identical machines.
