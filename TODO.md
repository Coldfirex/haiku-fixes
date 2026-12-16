# Open work and known issues

Only what is still to do. Finished work is in merged/; submitted PRs are in submitted/README.md.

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
Priority order (proposal):
 1. BMessage::Unflatten (every app, every IPC message; also old R5 formats) and BArchivable instantiation.
    IN PROGRESS 2026-12-12 (nvmm-audit): fuzz/bmessage/ (harness, findings). 3 fixes on branches
    bmessage-validate-field-layout, bmessage-validate-converted, dano-message-64bit: submitted as #1299, #1300, #1301; tested
    x86_64 + VM 109 gcc2/x86. Next: BArchivable instantiation; the infinite-timeout auto reply (README "Noted").
    BArchivable instantiation 2026-12-13 (nvmm-audit): fuzz/barchivable/ (harness, archtest, findings 1-47;
    campaign 7 on all fixes found nothing new). 27 fix branches submitted 2026-12-13 as #1374-#1402
    (not #1377, #1378; folders in submitted/). CodeReviewer FAILs on #1375, #1380, #1388 fixed and
    answered 2026-12-13. Submitted 2026-12-14: #1424 (spinner), #1426 (font widths), #1427 (app_server font size).
 2. Package Kit: .hpkg / .hpkr readers. Done 2026-12-13: fuzz/hpkg/ (P1, P2); submitted 2026-12-14:
    #1428 (hpkg-strings-count), #1429 (hpkg-heap-chunk-count). Item 3 (BFS images): 20 PRs submitted
    2026-12-15, #1492-#1496 and #1498-#1512. Open there: T (VFS recursion in iterative I/O, branch vfs-iterative-io-recursion),
    the image-file deadlock, U (negative inode ids). Record: fuzz/bfs/REVIEW-STATUS.md.
 3. Kernel file systems from disk images: BFS first (crafted image mounted on a scratch VM/USB, never a boot
    disk), then FAT, ext2, ISO9660/UDF, NTFS; plus attribute/index/query parsing. Kernel crashes: VM 108/109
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

## Audit the SMP and scheduler code (user request, 2026-12-12)

- Scope: src/system/kernel/smp.cpp (ICI/IPI paths, smp_*_ici, call_all_cpus,
  the deadlock/timeout handling), arch/x86 SMP bits (APIC IPIs, TLB
  shootdown), src/system/kernel/scheduler/ (load balancing, priorities,
  pinning, cpufreq/cpuidle hooks), thread.cpp sleep/wake paths.
- Known leads: priority-1 spinners delay priority-10 wakeups
  (nvmm-audit/performance.md); x86_cstates latency choices (KDL reboot fix: #1263).
- Found so far: ICI pool assert under a signal storm (#1275); wake-up penalty cycle (#1274); x86 TLB invalidation context skipped for foreign flushes (#1281); latency core index (#1296); set_scheduler_mode root check (#1297). Power saving choose_core NULL candidate (no repro), load/cpufreq read OK: see smp-audit/README.md.
  Open: KDL `cpu N` prints "PANIC: -1/8 CPUs are not trapped in the kernel
  debugger!" every time (photos PXL_20261212_165236672 ff). Cosmetic: after a
  hand-over the new CPU is still counted in sCPUsTrapped (it runs the debugger
  from debug_trap_cpu_in_kdl), so kernel_debugger_loop() sees 8, expects 7;
  expected count should add 1 when sCPUTrapped[cpu] (debug.cpp:875);
  invoke_smp_msg() gets haltCPU NULL in the multicast-self and !sICIEnabled
  broadcast paths (NULL deref if the message is SMP_MSG_CPU_HALT).
  _user_estimate_max_scheduling_latency() (scheduler.cpp:874, since 2013, Haiku
  same): get_random<int32>() % gCoreCount is negative half the time -> reads
  gCoreEntries[-1..-3] for a thread with no core (spawned, never resumed);
  and threadCount -= threadCount * 120 / priority makes the result always
  minimal_quantum for priority < 120. smp-audit/latest.c: 1M calls, all 100 us,
  no panic (laptop, stock 2027-18). Low impact; fix = get_random<uint32>, formula
  intent unclear. _user_set_scheduler_mode() has no root check (set_cpu_enabled has).
  -> both fixed, submitted as #1296 (core index) and #1297 (root check) (priority
  formula left alone).
  low_latency.cpp rebalance_irqs(): uses other->CPUHeap()->PeekRoot() before
  ASSERT(other != NULL), and reads that core's CPU heap without its lock (minor).
  Read and found OK: thread block/unblock/timeout (cancel_timer waits for a running
  hook), signal interrupt locking, ChooseNextThread, ChooseCoreAndCPU.
  arch_smp.cpp: arch_smp_send_ici() / arch_smp_send_broadcast_ici() write the
  x2APIC ICR (WRMSR) after only sfence; multicast has sfence+lfence since
  46b8479173 (its comment says WRMSR needs the load fence; Linux
  weak_wrmsr_fence = mfence;lfence). Effect if hit: target finds empty mailbox,
  message waits for its next interrupt (delay, no hang). x2APIC only under a
  hypervisor (VM exit serializes) or if firmware enabled it. Candidate one-line
  fix (add memory_read_barrier()); no reproduction, so not PR-ready.
- Method as for the other audits: read, write targeted stress tests
  (stress-ng --cpu-sched/--affinity/--yield, IPI storms, hotplug-less
  pin/unpin churn), test on the laptop and VM 108/109 (32-bit too).

## Stability with many disks attached (user request, 2026-12-15)
Attach about 10 disks to a test VM and look for anything that breaks: panics, hangs, wrong data, slowdowns.
Why: each disk has its own page writer, modified page queue, I/O scheduler and notifier thread. Two disks were
enough to find two kernel bugs on 2026-12-15 (page-writer-foreign-page, vfs-notifier-vnode-free).
- Setup: Proxmox VM with 10 small virtual disks (4 to 8 GB), mixed controllers: SCSI/AHCI, virtio, emulated NVMe and
  USB. Snapshot first, x86_64 (VM 108) and 32-bit (VM 109). Check free space on the host before. The disks share one
  host drive, so this is a stability test, not a speed test.
- Boot and detection: all disks found on every boot (20 boots); boot time with 1, 5 and 10 disks.
- Load on all disks at once: stress-ng revio, filerace, hdd and file copies with checksums, with some disks full.
- Mixed file systems: BFS, FAT, exFAT, ext2; also one slow disk (Proxmox I/O limit) among fast ones: it must not
  stall the others (global modified page quota).
- Mount and unmount in a loop while the other disks are busy; hot-plug and unplug USB disks under load (#1448).
- Low memory while all disks write.
- Afterwards checkfs on every volume, compare checksums, look for leaked threads, areas and memory.
- With and without the fixes named above.
Not started.

## NVMM: follow-ups (nvmm-audit/README.md, performance.md; #1234 nvmm-user-copy-order is submitted)
Not for submission alone: nvmm-ept-flush-reset (correct, no measurable effect).
Submitted: #1261 nvmm-nested-protect (move to merged/ when merged).
#1234 review (12akakor, 2026-12-12): nvmm_control_hook() passes the caller's data pointer to user_memcpy() without
IS_USER_ADDRESS() too (pre-existing). Separate PR, after #1234 (which adds the check to os_copy_from/to_user).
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

- B24 (an exception escaping the libnetservices2 HttpSession threads aborts the app): READY TO DECIDE.
  The PRs it waited for (#1321, #1322, #1323, #1325, #1328) all merged 2026-12-16. Read HttpSession.cpp on
  the new main first (README "Closed 2026-12-13"), then fix it or close it.
- Watch the open PRs for reviewer replies and answer them: #1295, #1316-#1318, #1347, #1348, #1372.
  The DruSatori bot reviews were all answered by 2026-12-14 (#1348 passed with no findings).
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

## Media Kit: update the system FFmpeg to the latest release (user request, 2026-12-10)
Test coverage reviewed first (media-test-coverage.md): the suite covers encoding and MediaConverter well but not
decoding real-world files, seeking, timing/metadata, damaged files or MediaPlayer, and has no baseline/compare.
Proposed: differential harness + FATE corpus + crash catching before the update.
Discussion draft for the team: ffmpeg-update-discussion.md (+ -LINK.txt, prefilled Proposal issue). Not posted.

The system uses FFmpeg 6.1 (libavcodec 60.31; HaikuPorts ffmpeg6-6.1.5-2, and ffmpeg6_x86 on x86_gcc2, see
build/jam/repositories/HaikuPorts/*). Update to the newest FFmpeg release (check its version first) and port the
ffmpeg media add-on (src/add-ons/media/plugins/ffmpeg) to its API. Expect substantial work: removed or deprecated
APIs (old channel layout fields, AVCodecContext/AVStream fields, frame/packet helpers, the encode/decode loops), so
plan it as a series of small commits, each building and tested, not one big change.
Starting points:
- Haiku Gerrit 10830 "ffmpeg: fix build with ffmpeg 8" (open since 2026-04, NOT_READY; about 20 lines in
  AVCodecEncoder.cpp and AVFormatWriter.*). This is only the build fix.
- Haiku Trac #14408 "ffmpeg addon: update to latest API" (open, R1/beta7), with a list of old calls to replace.
Needs: a HaikuPorts recipe or package for the new FFmpeg (both Tier 1 targets: x86_64 primary, x86_gcc2 secondary
x86); a build-package bump in the repositories files; tests that decode and encode on both targets with MediaPlayer
and MediaConverter (hf mediaconverter-audit tools: mcgen, mcprobe, mcrun.sh); and checking other users of the
FFmpeg libraries in the image (packages linked against ffmpeg6).

## Headless boot (boot to a command line): what is left (user request, saved 2026-12-13)

Done and submitted: #1362 (registrar shutdown deadlock without app_server), #1371 (launch_daemon drops a job
amended by settings/launch), #1377 (BApplication says why it failed and exits 1). Today headless works with a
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

## setsockopt: MCAST_* options always fail with EINVAL

Found 2026-11-30 while testing ipv4-multicast-refs. _user_setsockopt()
(src/system/kernel/fs/socket.cpp) copies the value into a
MAX_SOCKET_OPTION_LENGTH (128) byte buffer and returns B_BAD_VALUE for
anything longer. struct group_req is 136 bytes on x86_64 and
group_source_req is larger, so MCAST_JOIN_GROUP, MCAST_LEAVE_GROUP and the
source variants (RFC 3678) can never be used from userland, IPv4 and IPv6.
Same in Haiku master; _user_getsockopt has the same limit. Likely fix:
raise the limit to at least sizeof(struct group_source_req).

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

## XHCI: lost transfer after an endpoint stall hangs usb_disk I/O forever

Seen 2026-12-01 on the laptop (XPS 15 9560) with the Seagate Backup Plus
Slim (0bc2:ab26) during fsync-heavy testing: "transfer error on slot 12
endpoint 3: Stall", "recovered halted endpoint 3", then "TRB 0x... was not
found in the endpoint!". The waiting I/O never completes: a process stays
blocked on the "usb_disk callback notify" semaphore (1 h+, unkillable),
and the volume cannot be unmounted. 19 such errors in one syslog. Probably
in the xhci stall/halt recovery (the TD is dropped or not completed).
Evidence: laptop ~/t15585/evidence-usb-xhci-hang.txt.
Repro attempt 2026-12-04: fsstall loop plus a 2 GB dd write loop on
/fstest (stock bfs), then extended to 9 h overnight: 12 h in all, 0 XHCI
errors, no stall. Same physical port as 12-01 (hub 2 port 17,
SuperSpeed). So the fsstall + dd load alone does not trigger it; 12-01
also had the fsync patch and more concurrent fsync-heavy I/O. Not
reproduced; left open.

## BFS: transient "No space left on device" with 64 GB free (VM 109)

Seen 2026-12-12 by nvmm-audit, twice, in `jam -j2` builds in Desktop/sources/haiku on VM 109 (x86_gcc2,
stock 2027-1, /boot 79.9 GiB, 63.7 GiB free, no file size limit): `ld -r` for
objects/haiku_host/x86/release/build/libbe/icon/icon_kit.o (49 objects, 394872 bytes) failed with
"final link failed: No space left on device". The same command run by hand a minute later wrote the file
both to ~ and to the build directory. Not investigated. Lead: BFS returning B_DEVICE_FULL when the
journal log is full instead of waiting for it to drain (would fit the stalls of #15585); or something
else filling /boot for a moment. Logs: VM 109 ~/fuzz32/jam-stock.log, ~/sched32-jam.log (first attempt).
Seen again 2026-12-13 ~05:55 (nvmm-audit, jam -j2 libbe.so x86_gcc2 + x86, minutes after a fresh boot
following a snapshot rollback): the first try failed with "No space left on device", the retry passed.

## BFS: panic after a journal write error ("last transaction still open")

Fix written, not submitted: hf bfs-journal-ioerror/ (branch bfs-journal-ioerror, on top of bfs-fsync-durable;
fault-injection tested on x86_64; crash campaigns and 32-bit not run yet).

Seen 2026-12-01 on the laptop when the stuck USB disk (see the XHCI entry)
was unplugged: PANIC: last transaction (20440) still open! in
cache_start_transaction <- Journal::Lock <- Transaction::Start <-
bfs_unlink (thread fsstall). Photos of KDL: ~/.claude/downloads on the
Windows box (PXL_20261201_152506558.jpg, PXL_20261201_152547251.jpg).
Cause (RenkuOS main Journal.cpp): _WriteTransactionToLog() returns early
on errors (B_IO_ERROR when block_cache_get() fails, B_NO_MEMORY) before
cache_end_transaction(). A transaction big enough to be written at once
never raised fUnwrittenTransactions, so the next Journal::Lock() calls
cache_start_transaction() with the old one still open -> panic. Related:
a failed writev_pos() of the log only FATAL()s and then updates the
superblock as if the entry were on disk. A journal I/O error should end
the transaction (or abort it) and switch the volume to read-only.

## BFS: stale data from deleted files after a crash

Found 2026-12-01 in crash tests for #15585 (fsload harness): a file
written shortly before a crash can come back with blocks holding old
contents of deleted files. Metadata is journaled, file data is written in
place with no ordering against the transaction that allocated the blocks,
so after replay the file owns blocks whose new data never reached the
disk. Privacy issue as well as corruption. bfs-fsync-durable (deferred
frees) only stops freed blocks from being reused before the free is
logged; it does not order new data before the allocating transaction.
The reuse itself was confirmed byte for byte on 2026-12-15: see upstream-notes/bfs-crash-reused-freed-blocks.md.
Fix would be ext4-style "ordered" mode: write a transaction's newly
allocated data blocks before its log entry.

## BFS: used-blocks count drifts after aborted transactions

Seen in full-disk soaks, stock included: mount reports "volume reports N
used blocks, correct is M" (off by a few blocks on stock). AllocationGroup
counters and superblock used_blocks are updated in memory and not
restored when a transaction is aborted (see the TODO in
AllocationGroup::Allocate()). Harmless (corrected at mount), but statfs is
slightly wrong until then.

## VFS: every unlink() frees the parent directory's vnode

common_unlink() (src/system/kernel/fs/vfs.cpp) releases the directory
vnode with dec_vnode_ref_count(vnode.Detach(), true, false), i.e.
alwaysFree = true (from bc46fb3e, "vnode undertaker", 2026-08-06). So a
directory that is not otherwise referenced is freed and read back after
every unlink, and free_vnode() calls the file system's fsync() for it
each time. With a durable fsync() that made deleting many files ~30x
slower on BFS (worked around in bfs-fsync-durable: no log write for
nodes without open descriptors). Looks unintended for the parent; worth
asking upstream.

## BFS: explicit index key-length check (follow-up agreed on #994, merged 2026-12-15)
Reviewers KevinAdams05 and dcbeckman: check the key length against the index type before
BPlusTree::Insert() instead of relying on its B_BAD_VALUE. Do it for all three places that use
that meaning (#994's Inode index update, #715's removal step, checkfs) in one small PR.
See merged/bfs-index-enospc/STATUS (2026-12-09 entry).

## BFS: size/last_modified index behind the inode after a crash

Seen 2026-12-05 on VM 108 (x86_64) during boot-disk tests, stock bfs and
with bfs-index-enospc alike: after a hard reset and the journal replay of
/boot, "Could not find value in index "size"!" and the same for
"last_modified" in about 1 of 3 replays (stock 2 of 7, fixed 2 of 6).
checkfs -c stays clean (it does not compare index entries with the
inodes). Likely cause (code reading, not verified): a growing file's new
size is committed with each write transaction, but the size and
last_modified indices are only updated on close (bfs_free_cookie), using
the old value kept in memory. A crash while the file is open leaves the
inode ahead of its index entry; the next update after replay looks for a
value that is not in the index. Harmless message, but the index is stale
for that file (queries by size/last_modified can miss it) until it is
updated. Evidence: hf/merged/bfs-index-enospc/evidence-vm108-resetctl-stock.txt.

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
  waiters in KDL. net-interface-lock-deadlock/readd.sh. Cause not looked for.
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

## Build: look into making compiles faster (PAUSED 2026-12-09, user: save for later)
First pass: see build-speed/STATUS (kernel builds in 25 s; OS overhead ~14%: runtime_loader eager binding with
SysV hash, malloc locks, exec faults; jam fixed 3.6 s). Full build profiled too. Next step when resumed:
candidate 1 (relink cc1 with GNU hash / local binding, measure on the laptop; tree ~/t15585/benchsrc kept).
Other ideas not yet tried: jam -j level vs CPU count, ccache, precompiled headers, -O level and debug info for
test builds, generated/ on a faster disk or tmpfs.
Reference: Linux 7.5 faster builds, https://www.phoronix.com/news/Linux-7.5-Faster-Builds

## Post-quantum cryptography support (user request, 2026-12-12)
First-pass review done: pqc-review/STATUS (TLS already hybrid X25519MLKEM768 on x86_64/x86_gcc2/arm64; SSH PQ
on x86_64). Open work, in order:
- riscv64: openssl3 3.0.14 -> >= 3.5.
- Package/repo signing: Haiku repos are minisign-signed (Ed25519) but pkgman never verifies; RenkuOS repos unsigned.
  Step 1 verify repo.minisig in the package kit (OpenSSL can do it, see pqc-review), step 2 add a hybrid
  ML-DSA signature. SAVED FOR LATER (user 2026-12-12: "no, save for later"); plan in pqc-review/STATUS.

## Kernel RNG (found by the PQC session 2026-12-12; kernel area = nvmm-audit session)
User 2026-12-12 "do 1 and 2": submitted as #1288 (Yarrow RDSEED/RDRAND) and #1289 (secure_get_random(), depends on
#1288); evidence in kernel-rng/. Left: (3) Yarrow -> ChaCha20: SAVED FOR LATER (user 2026-12-12).
Details: pqc-review/STATUS ("RNG note"). Checked 2026-12-12: both true on main.
- secure_get_random() (src/system/kernel/util/Random.cpp) is a simplified MD4 over counter, system_time,
  thread id, cpu, real_time_clock and previous output, with no entropy pool. It picks the stack-protector canary
  and user ASLR (VMUserAddressSpace.cpp). Haiku same (to check).
- Yarrow's only built-in entropy is thread_yield timing + system_time; hardware sources are only virtio-rng,
  AMD CCP and JH7110. No RDRAND/RDSEED use (arch_cpu.cpp only names the feature bit).
Suggested order, if the user wants it: RDRAND/RDSEED as an extra entropy source -> secure_get_random() from the
CSPRNG -> Yarrow to ChaCha20. Each a separate small change with its own tests.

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

## virtio-scsi: disks on the Proxmox virtio-scsi controller are not found (user request, 2026-12-14)
Seen on VM 108 (x86_64, hrev60072+2732 nightly, q35, scsihw virtio-scsi-pci)
while setting up the #1448 unplug test. A volume attached as scsi1 through the
Proxmox config did not appear in /dev/disk after a hot-add, nor after a full
power cycle with it in the config: `listdev` shows the Virtio SCSI controller
(1af4:1004), but `mountvolume -lh` lists only nvme/0, the AHCI disks and the
DVD drive. So it is not only a missing hot-plug rescan: either the virtio_scsi
driver does not attach on this setup, or it finds no targets. Hot-add support
(rescan on a virtio-scsi event) would be a second step after that.
Why it matters: with the API token (no root, so no drive_add/device_add), a
virtio-scsi hot-unplug is the only way to pull a disk out from under a
running VM, for #1448-style tests. Start: src/add-ons/kernel/busses/scsi/
virtio, its syslog lines at boot, and whether the disk shows with
scsi1 attached on VM 109.

## BFS: deadlock between bfs_io() and a write to the same image file (2026-12-15)
Reproduced on the unmodified nightly on VM 109 (BFS image file on a BFS volume, heavy writes, within minutes): the I/O
notifier thread waits for an inode lock that only it can get released; all I/O
of the boot disk stops. Same code in Haiku, air/OS, R5OS. Traces and analysis:
fuzz/bfs/image-io-deadlock/. To do: choose a
fix (the stack overflow fix vfs-iterative-io-recursion does not cover it).

## Network stack: deadlock at boot, empty desktop without network (2026-12-15)
Seen once on VM 108 (x86_64, stock hrev60072+2732) after a hard power cycle;
it hung for 30 minutes until the next power cycle. Two locks in opposite order
(KDL screenshots in net-interface-lock-deadlock/):
- net_server's DHCPv6 thread: `get_interface()` ->
  `Interface::CreateDomainDatalinkIfNeeded()` holds the interface lock ->
  `ethernet_frame_init()` -> `register_device_deframer()` waits for the
  device's receive lock.
- /dev/net/virtio/0 consumer: `device_consumer_thread()` holds the receive
  lock -> `ipv4_receive_data()` -> `datalink_is_local_address()` ->
  `get_interface_address_for_destination()` holds "net interfaces" ->
  `Interface::AddressForDestination()` waits for the interface lock.
net_server, SLAAC and the user's launch_daemon (NetworkWatcher) then wait for
these locks, and Tracker and Deskbar wait for launch_daemon. It needs a packet
to arrive while the first IPv6 user of an interface sets up its datalink
protocols. Seen again on VM 108 (nightly kernel and network code, bfs test build), 2026-12-15
13:24, at the boot after a hard reset, with the lock holders this time: the
consumer thread holds "net interfaces" and "device interface receive" and waits
for the interface lock "/dev/net/virtio/0"; SLAAC holds that one
(CreateDomainDatalinkIfNeeded() -> ipv6_datalink_init() ->
register_device_handler()) and waits for "device interface receive". So any
first IPv6 user of the interface can do it, not only DHCPv6. Text of locks and
backtraces: net-interface-lock-deadlock/108-2026-12-15-1324-*.txt.
Third time 13:41 the same day (same five threads waiting, '-1341-waiting.txt'):
2 of 6 boots of VM 108 after hard resets. Frequent enough to fix soon.
Perhaps seen again on VM 109 (x86 gcc2, nightly kernel, bfs test build),
2026-12-15 11:08, after a hard reset: no network, no line from DHCP, DAD or
SLAAC after the first DISCOVER, CPUs idle; no backtraces taken
(fuzz/bfs/all21-logs/r9-boot.txt).
Not the DHCP deadlock #1130 (userland, merged) and not the spinning
net_server above. Before fixing: PR search, upstream Haiku, forks.
- BFS: checkfs (repair) writes its bitmap back even if inodes could not be opened (Out of memory on 32-bit): data loss risk, not reproduced yet: fuzz/bfs/checkfs-enomem-repair/

## One disk timeout: all later I/O fails, freed memory is overwritten (AHCI, VM 109)

Seen 2026-12-16 on stock nightly 2732 (x86_gcc2, AHCI boot disk), provoked by
the test itself: the VM sat in the kernel debugger for minutes during a
`checkfs -c /boot` read. After `co`:

1. `ahci: ExecuteAtaRequest port 0: device timeout`, abort of command 0x25.
2. Every later read and write failed ("could not read block 24922: bytesRead:
   0, error: No error", "PageWriteWrapper: Failed to write page"), although
   PortReset() had reported the link up again.
3. `PANIC: ASSERT FAILED Slab.cpp:1351 *(uint32*)object == 0xdeadbeef`, twice,
   for objects of "block cache buffers": something wrote to a freed buffer.

Two questions, cause of both unknown:
- Why does I/O not recover? A real disk that is slow once (spin-up, bad
  sector) could take the system down the same way. Also "No error" with 0
  bytes read is a wrong status.
- Who writes to the freed buffer? PortReset() stops the port before the
  request is aborted, so late DMA is not the obvious answer; the block cache's
  read error path is the other candidate.

To reproduce without the debugger: pause the disk in QEMU, or a blkdebug /
throttled drive, for more than the driver's 20 s timeout.
Log: perf-audit/results/disk-timeout-109/serial.txt
