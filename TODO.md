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
    2026-12-15, #1492-#1496 and #1498-#1512. Open there: none (T and the image-file deadlock: #1666; U: index misses = #1494,
    bad inode ids = #1737). Record: fuzz/bfs/REVIEW-STATUS.md.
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
Phase 1 (32-bit) done 2026-12-18: many-disks-stability/STATUS.md (found a scsi_periph bug, PR #1616; full-disk hang that matches #1593).
Owner since 2026-12-19: nvmm-audit (alan-be), handed over by the PR watcher. Phase 2 (x86_64) rerun with #1511.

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

## NVMM: send our merged NVMM-specific fixes to DragonFlyBSD (user request, 2026-12-20)
RenkuOS pulls NVMM from DragonFlyBSD (sys/dev/virtual/nvmm). Send our merged changes to shared NVMM code there, not the
Haiku/RenkuOS glue (nvmm_haiku.cpp, os_* wrappers in nvmm_os.h). Checked against DragonFlyBSD master on 2026-12-20:
- Sent 2026-12-20: #1223 as DragonFlyBSD PR #103 (https://github.com/DragonFlyBSD/DragonFlyBSD/pull/103, fork branch
  Coldfirex/DragonFlyBSD nvmm-cpuid-15-no-crystal). Watch it; DragonFlyBSD lands PRs by pushing to master (shows "closed").
  DragonFlyBSD still passes the host leaf through (x86/nvmm_x86_vmx.c:1477, `case 0x15` falls into `case 0x16: break`).
  The patch applies as is. Its commit message cites the Linux guest symptom.
- Not applicable: #1262 (kick only CPUs running the guest): vmx/svm_tlb_flush() are `#ifdef __NetBSD__` there, and
  DragonFlyBSD's nvmm_os.h says "os_ipi_kickall() not used". The guest_enter/leave half is glue for our kick.
- Glue only, nothing to send: #1224, #1225, #1226, #1227, #1234. Not ours: #612, #1444 (Haiku imports), #619 (12akakor).
Recheck this list when another NVMM PR of ours merges. DragonFlyBSD takes GitHub PRs (user, 2026-12-20). Author
commits with the GitHub no-reply address, not the user email. Ask the user before sending anything.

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
LAPTOP FREEZE 2026-12-19 ~18:55 (t175, the 12-01 repro conditions, USB disk healthy): NOT an XHCI stall. No xhci/usb_disk lines at all;
from the first seconds of stress-ng, "PageWriteWrapper: Failed to write page ...: General system error" (B_ERROR), ~10k distinct pages,
then "low resource pages: critical", then a black-screen freeze after ~1 h 50 min (power cycled 2026-12-20). Lead: pages beyond the
end of a file being truncated (trfs/iomix): FileMap::_Cache() returns B_ERROR past the cached map end, and PageWriteWrapper::Done()
requeues failed file pages, so they pin memory for good. Kernel was main (no page-writer-failed-writes). Next: reproduce on a VM
(trfs + iomix on a scratch disk, watch "Failed to write page" and free pages), then decide: drop pages past EOF, or fix the race.
Evidence: page-writer-failed-writes/evidence/t175-laptop-freeze-2026-12-19.txt.
UPDATE 2026-12-20: the "Failed to write page" lines are fixed by RenkuOS/Source#1757 (hf submitted/page-writer-truncated-transfer):
a write cut short by a truncate was counted as failed. They were not the freeze (memory stayed flat in b196). Freeze itself: still open.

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
Re-read 2026-12-18 (code on main 76688df9fd, evidence file): the Stall /
"recovered halted endpoint" / "TRB not found" lines all came at plug-in,
during partition identify (iso9660/bfs probes), and every one recovered:
the volume mounted right after. None is near the 07:14 hang, so they are
not shown to be its cause (the "not found" is probably the stalled TD's
Event Data TRB event arriving after the TD was completed: harmless). All
usb_disk notify waits time out after 10 s (also in the 2026-11-30 tree) and
its retries are bounded (3-8), so a single lost transfer cannot block for
1 h; the hang needs a loop above usb_disk or a wait elsewhere. Next: a
repro on the laptop (3092) with the fsync-heavy load, capturing every
thread's state and syslog at the moment of the stall. Owner: PR watcher
session (claimed 2026-12-18 in COORDINATION.md).
Repro 2026-12-18 19:45-23:46 on the laptop (stock 3092, same Seagate disk,
scratch BFS /fstest): fsstall + 2 GB dd loop + stress-ng hdd with fsync,
4 h, never restarted: 0 stalls (dd 217, hdd 120, fsstall 65 rounds; longest
single fs op 2.9 s), checkfs clean after. The syslog has 12 "TRB ... was not
found in the endpoint (slot 5 endpoint 3: Stopped (length invalid))" lines,
each after "transfer error ...: Stall" and "recovered halted endpoint 3",
but all at plug-in during partition identify, before the volume mounted,
and none during the 4 h load. That fits the 12-18 re-read: the completion
code is Stopped (length invalid), the stop event for the stalled TD after
recovery, not a lost transfer. Not reproduced again; the next try needs the
12-01 conditions (the fsync patch plus several fsync-heavy writers).
Owner since 2026-12-19: nvmm-audit (alan-be), handed over by the PR watcher.


## #1448: USB unplug loops write-backs and loses boot-disk data (owner nvmm-audit since 2026-12-19)

Handed over by the PR watcher (user request: part of the disk/USB hangs, but
only after the fixes it needs). Order:
1. Submitted, waiting to merge (keep green; the PR watcher rebases #1718):
   #1593 page-writer-unwritable-rest, #1592 block-cache-failed-read
   (perf-scaling), BFS chain #1495 -> #1563 -> #1717 -> #1718.
2. Not submitted, must go first:
   a. vfs-notifier-vnode-free (perf-scaling): open question in its STATUS.
   b. page-writer-failed-writes (nvmm-audit since 2026-12-19): x86_64 and
      32-bit soaks done; left: unplug test of the 12-17 version, rebase on
      #1593 (same lines), REVIEW.md, duplicates, PR.md. No code overlap with a.
      Overlaps vm_page_writer.cpp with file-cache-disable-endless-flush.
   c. bfs-journal-ioerror (headless-boot), on #1718: without it the joint
      set panicked 5 of 5 ("last transaction still open").
      READY for the joint tree (2026-12-20): bfs-journal-ioerror-v5 at
      0a18707722, step 2 passed on x86_64 and 32-bit (VM 109, 07:52). A 32-bit
      NVMe build of nvme_disk from main needs f1a3959524 (or e6cff8a548), GCC 15.
      UPDATE 2026-12-20 09:20: take e9da945612 ("bfs: fail fsync() after the journal
      failed", on 0a18707722, 7 lines in kernel_interface.cpp) too. x86_64 step 3
      done (36 hard resets, clean); 32-bit step 3 + fsync check queued on VM 109.
      FINAL 2026-12-20 11:46 (bfs-reset): head e9da945612 passed 32-bit (VM 109: fsync
      after the failure = I/O error, 39 replays clean, soak clean), x86_64 the same,
      laptop USB real-hardware soak clean. Nothing else lands on it (a72e40d6cc
      message reworded at PR time: new ids, same code). Left on my side: the
      32-bit step 4 unplug run of the joint set; a physical USB pull if the user can.
3. Then io-scheduler-notifier-teardown, usb-disk-removed-request,
   vfs-unmount-root-ref (reviewed, PR.md drafted, 32-bit joint 5 of 5
   clean). Left: x86_64 soak of the full set on VM 108 (main + 1 + 2a-c +
   these 3), then submit, each PR naming the order.

## Boot stalls after a warm reset (qm reset) on VM 109, once (nvmm-audit, 2026-12-20)
t192 B: after the mkfs panic, qm reset; the boot stopped right after package_daemon verified /boot/home/config, where a good boot
publishes graphics/virtio/0 (virtio_gpu) next; no ping, CPU in HLT, 20 min. Phase A's warm reset came back fine. Suspect virtio_gpu
after a reset without power-off. Evidence: scsi-lun0-not-connected/evidence/t192-B-warm-reset-boot-stall.txt. Low priority; repeat later.

## BFS: mkfs panics in remove_vnode() when creating an inode fails (nvmm-audit, 2026-12-20)
hf bfs-init-remove-vnode/ (e0875e1f84, PR.md draft). Any I/O error during mkfs; tests t193 (32-bit), t194 (x86_64) queued.

## BFS: panic after a journal write error ("last transaction still open")

Fix written, not submitted: hf bfs-journal-ioerror/ (rebased as bfs-journal-ioerror-v5 on #1718 v5 + #1656).
Step 2 under the kernel (blkdebug, VM 108): case A (failed write-backs) base panics, fix survives read-only.
Case B stalled on both builds: explained 2026-12-20 as the stock 2732 nvme_disk missing #1513 (lost
notification of a partly failed bounced write). Next: rerun A and B with nvme_disk from main in the test
package, then 32-bit, crash campaigns, soak.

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
AllocationGroup::Allocate()). It is corrected at mount, but statfs is
slightly wrong until then. Not harmless: a full group with too high a free
count gets a "largest range" of length 0, and freeing a run at its block 0
then fails the assertion in AllocationGroup::Free() (kernel panic, VM 109,
2026-12-16). Evidence: perf-audit/results/bfs-allocator-assert-109/README.md.
Fix: #1495 (updated 2026-12-18 to restore the groups too); waits for review and merge.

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

## virtio-scsi: disks on the Proxmox virtio-scsi controller are not found (user request, 2026-12-14)
Submitted as #1613 (2026-12-18), hf submitted/scsi-lun-nonzero. Three causes found 2026-12-17/18 (PR watcher session): the bus scan stops when LUN 0 is empty, the scan sends INQUIRY with an
uninitialized CDB, and every command carries the LUN in CDB byte 1 (RDPROTECT for SCSI-3). Fixed in scsi-lun-nonzero/:
32-bit (VM 109) and x86_64 (VM 108) tested 2026-12-18, all cases pass, no boot-time cost; review and PR text still to do.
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


- BFS: checkfs (repair) writes its bitmap back even if inodes could not be opened (Out of memory on 32-bit): data loss risk, not reproduced yet: fuzz/bfs/checkfs-enomem-repair/
Again 2026-12-16 15:05:58 (VM clock), VM 108, x86_64, 1 to 2 minutes after a boot: ld of kernel_core.o, 47 GiB
free, 3.8 GB memory free, nothing from BFS in the syslog (bfs 3e9b26ac); three repeats were fine. The
build has only just written many small files at that time.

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
2026-12-17 (perf-scaling): script fuzz/ahci-timeout test in S1/ahcito.sh. First run did nothing: qom-set of
`x-bps-total` does not change a Proxmox throttle group (read-back 0); next run sets `limits` as JSON
and aborts unless the read-back matches. Run it on stock, then with #1592 (block cache unmarks
busy_reading before checking the read result): that may be the freed-buffer writer.
2026-12-18 VM 108 (x86_64, SSD, stock 2732, non-boot SATA disk): `limits` JSON works; with raw-device
reads and a sync writer, a 60 s throttle to 512 B/s gave 4 "device timeout" + abort of 0x25, and I/O
recovered fully (8 files md5 OK, new write, unmount), no panic. Not reproduced there; next: VM 109
(x86 gcc2, the original case) with a 300 s stall.
300 s stall on VM 108, twice: 16 timeouts (4 reads 0x25, 12 writes 0x35), one dd read and 12 page writes
failed with "Device timeout"; afterwards all reads OK, a new 8 MiB file written and read back the same,
unmount OK (a first "busy" was the test's own writer still running). x86_64 recovers. VM 109 next.
Owner since 2026-12-19: nvmm-audit (handed over by perf-scaling, part of their disk/USB hang work). Script: perf-scaling S1/ahcito.sh.
- BFS: a repairing checkfs can leave blocks of files that grow meanwhile marked as free (fuzz/bfs/repair-misses-growing-files)
- **BFS panics when one block can't be written:** "could not write back 2 blocks" ~1780 times, then PANIC "no space in log after sync (8 for 1020 blocks)!" in bfs_create() (perf-scaling, VM 108, blkdebug bad sector; evidence submitted/block-cache-failed-read/evidence/journal-panic-bad-sector-108-x86_64.txt). Journal waits for blocks that can never be written. Taken by headless-boot: bfs-journal-ioerror-1448 (_FailTransaction(), fixup be1129769f), see bfs-journal-ioerror/STATUS.
- **FAT deadlock between sync and the page writer** (perf-scaling, found 2026-12-17): dosfs_sync() holds pm_fatlock while it writes file data; the page writer holds a file map and wants pm_fatlock. Same in Haiku, air/OS, R5OS. Plan in fat-sync-deadlock/STATUS.md.
- **vfs, follow-ups of #1558:** a dup()/fork()/SCM_RIGHTS at the same time as the last put_fd() leaves a disconnected descriptor open, and the forced unmount waits for it; src/tools/fs_shell/fd.cpp has the old put_fd(); "2 blocks could be freed" after dd loads with forced unmounts, on main too. See submitted/vfs-put-fd-race/STATUS.

## VM: opening a file without cache loops forever when it cannot be written back (found 2026-12-17)
file-cache-disable-endless-flush/: fix written, not built or tested. fsync() hides such errors, too (from reading). Goes on top of page-writer-failed-writes.
Owner since 2026-12-19: nvmm-audit (handed over by perf-scaling; branch vm-write-error-report, bundle in perf-scaling's scratchpad, base main 535b0729ea, stacked on #1593, vfs-notifier-vnode-free and page-writer-failed-writes).

## uptime prints "up ???? days ??:??" with the Renku repository's coreutils 9.11-2 (user request, 2026-12-18)
Seen on a fresh x86_64 install (nightly hrev60072+3092, built 2026-12-17; a VirtualBox VM), right after a reboot:
`uptime` prints "up ???? days ??:??". The kernel's boot time is right: get_system_info() boot_time was 182 s before
now and system_time() was 182 s. Machines that took coreutils 9.12-1 from HaikuPorts print "up 2:33" (laptop, VM 108,
VM 109); the Renku repository still serves 9.11-2, so `pkgman update coreutils` keeps 9.11-2. To do: find whether
9.11 or the Renku 9.11-2 build gets the boot time a wrong way on Haiku (gnulib boot-time.c, readutmp; no utmpx on
Haiku), and whether moving the Renku repository to 9.12 is the whole fix. The user also asks for the output to read
"0 days, H:MM" right after a boot; GNU uptime omits days under one day, so that would be a local change: decide later.
The VirtualBox VM got coreutils 9.12-1 from the user's update the same day and now prints "up 0:04", so 9.12 fixes it; any machine with the Renku repository's 9.11-2 still shows the bug.

## broadcom43xxn: does not build with gcc 14+, and two callers use the result of void stubs (found 2026-12-18)
Found by a native full build (jam haiku.hpkg) on the VirtualBox VM, x86_64, gcc 15.3, main 76688df9fd. CI and the
nightly use gcc 13, where these are warnings, so nothing fails there. With gcc 15, 5 files of
src/add-ons/kernel/drivers/network/wlan/broadcom43xxn fail (if_brcms.c, brcms/aiutils.c, glue_brcms.c, glue_rx.c,
glue_tx.c): about 20 functions called with no declaration in scope (snprintf, pci_read_config_dword,
brcms_glue_chip_report, brcms_c_recv, bcma_host_pci_*, ieee80211_stop_queue, ...) and 3 functions with no return type
(brcms_c_calc_ack_time/_ba_time/_cts_time, glue_brcms.c:4113, 4131, 4146). Everything else in haiku.hpkg builds.
Worse than a build break, in the shipped (gcc 13) binary:
- glue_brcms.c:3275 `phytxant = brcms_c_stf_phytxchain_sel(...)`: the definition (glue_rx.c:673) is a void stub, so
  phytxant gets whatever is in the return register.
- glue_brcms.c:3457 `if (brcms_b_txstatus(...))`: also a void stub (glue_rx.c:666), so MI_TFS is set at random.
  In Linux both return values (u16 / bool morepending).
- Implicit declarations assume int: check that none of the undeclared functions returns a pointer or 64-bit value.
Duplicate check 2026-12-18: open #1352 (DruSatori, "build: allow building with clang", head b75462f9a9) already
declares these, adds the includes, and gives brcms_b_txstatus (bool) and brcms_c_stf_phytxchain_sel (u16) real
return values. So no PR from us; recheck the gcc 15 native build when #1352 merges and drop the local
UserBuildConfig on the VirtualBox VM. Old plan, only if #1352 is dropped: add the missing
prototypes/includes and return types, give the two stubs the Linux return types and values. No BCM43224 here, so
build-only testing plus a careful review; tell the driver's author. Local workaround on the VirtualBox VM:
build/jam/UserBuildConfig turns the two errors into warnings for this directory.

## FAT: extendfile() flushes the file's own cache with the node lock held (found 2026-12-18)
fat-extendfile-flush-deadlock/: stock deadlock under low memory (cp in extendfile -> vn_fsync_buf ->
file_cache_disable waits for a page the FAT page writer holds; the page writer waits for cp's node lock).
Seen in the FAT soak of vfs-notifier-vnode-free on VM 108 (control build). Not fixed; owner perf-scaling.

## block_cache: ASSERT CanBeWritten() reusing an unused dirty block (32-bit, FAT; found 2026-12-18)
block-cache-unused-write-assert/: panic at the start of the FAT soak on VM 109 (control build, no #1592).
Seen once; cause not found yet. Owner perf-scaling.

- FAT: stress-ng --revio ENOSPC on a fresh 4 GiB FAT32 volume (fat-revio-enospc/STATUS.md), perf-scaling.

## BFS: open() of a name being unlinked fails with EBUSY or B_BAD_DATA FIX: #1738 (submitted/vfs-entry-cache-stale-hit).

Seen 2026-12-19 with bfs-create-entry-cache/cerace.c (4 threads create+unlink, 2 open the same 4 names) on main and
with that fix: per 60 s round dozens of open() failures with EBUSY (get_vnode() gives up on the busy vnode of a file
being removed) and a few B_BAD_DATA (bfs_lookup() found the entry, the inode was freed before bfs_get_vnode() read
it). POSIX open() can only succeed or fail with ENOENT here; Linux holds the dentry until the inode is gone. To do:
exact counts (cerace now counts each kind), Haiku code compare, cause of each, fix. Owner: bfs-reset.
2026-12-19 run 8 (bfs-create-entry-cache/STATUS): all EBUSY and B_BAD_DATA come from entry cache hits (the name still maps to the id of a file being deleted). Also open: about 1 open() per 20 million operations fails with B_ERROR that no kernel B_ERROR path logged.

## pwrite() returns a short count when the file is cut by open(O_TRUNC) during the write FIX: bfs-open-trunc-gaplock (on #1658)
ftruncate() case fixed by #1658. open(O_TRUNC) fixed by bfs-open-trunc-gaplock (32-bit t188: 1171 and 1305 short writes -> 0 and 0);
Inode::Create() O_TRUNC is not reached for files (the VFS creates with O_EXCL). Left: real hardware run (laptop), then PR (stacked on #1658).
- BFS/VFS (finding W, owner bfs-reset): rare "inode at N requested!" with N = 0xffffffff0010000a (upper half all ones) on x86 gcc2 with #1737, 1 in ~56 M cerace operations (submitted/vfs-entry-cache-stale-hit/STATUS 20:38). Next: stack of the request on 32-bit (arch_get_stack_trace, symbolize offline).



## SCSI bus scan: a disk at LUN 1+ with no LUN 0 is never found (virtio-scsi on Proxmox; found 2026-12-20, nvmm-audit)
STATUS 2026-12-20: port of Haiku ce17eedf6b in hf scsi-lun0-not-connected/ (8c9bc994ca): finds the LUN 1 disk on 32-bit (t191); I/O
on it pending (t193 VM 109, t194 VM 108, with scsi_periph 2267f98fa8: the stock 2732 one made mkfs fail, see bfs-init-remove-vnode).
Both arches (t186 VM 109, t189 VM 108): a disk added as scsi1 on scsihw virtio-scsi-pci does not appear; virtio_scsi does attach
(MSI-X 4 vectors), the bus scan just finds nothing. Cause: Proxmox (PVE/QemuServer/DriveDevice.pm) puts scsiN at scsi-id=0,lun=N on
virtio-scsi, so scsi1 alone is target 0 LUN 1 with LUN 0 empty. bus_managers/scsi/device_scan.cpp scsi_scan_bus() breaks out of the
LUN loop when LUN 0 is not found; scsi_scan_lun() treats an INQUIRY answer with peripheral qualifier 3 (no LU, target present)
the same as no target. Linux scans sparse LUNs / uses REPORT LUNS (SPC-4 6.33), which QEMU answers at LUN 0. Fix idea: break only
when the target does not answer at all (TUR selection timeout or no INQUIRY), keep scanning when LUN 0 answers "no LU". Before fixing:
duplicate search; test on VM 108/109 with scsi1 only, and scsi0+scsi1 (regression). Evidence: page-writer-failed-writes/evidence/t186-virtio-scsi-2026-12-20.txt, t189-virtio-scsi-x86_64-2026-12-20.txt.

## Block cache: write-back error message prints errno (bfs-reset, 2026-12-20)
block_cache.cpp BlockWriter::_WriteBlocks() and get_cached_block(): after a short transfer (the device failed partway)
they log and return errno, but read_pos()/writev_pos() set errno only when they return -1 (also in the kernel,
libroot uio.c is built into it), so the log says "could not write back N blocks (start block B): No error" and a short
read can return a stale error code. Behaviour is otherwise right
(the write counts as failed). Fix: errno only after -1, B_IO_ERROR after a short transfer. Seen in the blkdebug runs above.
Branch block-cache-write-error made 2026-12-20 (Haiku 38f6c0f8d1 import + own fix, read path too), see block-cache-write-error/STATUS; next: builds and a blkdebug run.

## vfs: removed files wait for the single vnode undertaker (found 2026-12-20)
vfs-close-free-removed/: the last close() of a removed file only queues it for the one undertaker thread; behind
BFS journal waits, a FAT disk filled with removed files (fat-revio-enospc). Fix written (free directly on the last
userland close()), A/B queued on VM 109. Owner perf-scaling.

## nvme_disk: 32-bit build break and stack overwrite in nvme_qpair_construct() (bfs-reset, 2026-12-20)
libnvme nvme_qpair.c passes the address of an unsigned long local to nvme_mem_alloc_node(), which stores a
phys_addr_t (64-bit on 32-bit x86): it writes 4 bytes past the local on the stack, and the trackers' physical
addresses are cut to 32 bits (wrong DMA addresses if the trackers land above 4 GiB with PAE). GCC 14+ refuses to
build it even with the Jamfile's -Wno-error: main (5e6e94a9e7) does not build nvme_disk for x86_gcc2 with the
VM 109 toolchain (gcc-x86 15.3.0); the stock 2732 package was built with an older compiler. Upstream Haiku fixed it:
f1a3959524 "nvme: use phys_addr_t in nvme_qpair_construct()" (2026-10-16). No RenkuOS PR or main commit has it
(checked 2026-12-20). Plan: import PR cherry-picking f1a3959524, tested on both archs with an NVMe drive. Used
locally (own equivalent e6cff8a548, to be replaced by the cherry-pick) for the 32-bit bfs-journal-ioerror runs.
2026-12-20: import branch nvme-phys-addr-import made (cherry-pick -x of f1a3959524 + ledger row), see nvme-qpair-phys-addr-import/STATUS; next: builds and NVMe I/O tests on both archs, laptop NVMe, PR.

## Page tables never freed on munmap: random mmap+munmap loops wire all RAM, laptop hangs (nvmm-audit, 2026-12-20)
SUBMITTED 2026-12-20 as RenkuOS/Source#1756 (hf submitted/vm-free-page-tables). Left: arm64 follow-up, riscv64 check.
hf memory-runaway-slow-disk/. t198 (stock 3092, t175 load): "used" +600 MB/min to all of RAM in 66 min, processes ~1 GB,
no "low resource" warning, then ssh dead, ping alive. Likely the t175 freeze. Next: VM repro with a throttled disk.

## Laptop /boot: index "size"/"last_modified" values not found, 1373260 blocks could be freed (nvmm-audit, 2026-12-20)
- First "Could not find value in index" at 07:06:15, right after stock 3092 came back from t197 (BFS from main 83642875 on /boot
  about 06:35-07:04, no index lines then; none in syslog.1 up to 06:32). 351 lines until 10:35, all "size" or "last_modified".
- checkfs -c /boot 10:34 (perf-scaling, live volume): exit 0, 0 not allocated, 0 already set, 1373260 blocks could be freed.
- BFS on main since the 3092 build (Dec 17): only f812caeaad (grow) and b38557d0db (Reinitialize); nothing in Index/Inode
  update paths. Candidates: the t175 freeze + power cycle about 06:00 (journal replay) and the t198 freeze at 08:34.
- Next: which inodes (bfs debug or a find over size/last_modified queries vs stat); repair (checkfs without -c) only with the
  user's OK (no laptop disk repairs without asking).
- Decision 2026-12-20 (user asked; advice: no repair now): checkfs never checks index contents (CheckVisitor rebuilds an index
  only when its B+tree is structurally invalid), so a repair would not touch these entries; they are the stale entries my #1614
  removes (crash with a growing open file). A repair on the mounted /boot writes back the check bitmap: blocks of files deleted
  but still open are unreachable by the walk, so they would be freed while in use (double free later). Next: after a fresh
  reboot, checkfs -c again; if "could be freed" drops a lot it was open-deleted files, if not, repair from another boot medium.

## 32-bit disk I/O panics under write+truncate load (nvmm-audit, 2026-12-20)
UPDATE 2026-12-20: the dma_resources ASSERT is fixed by RenkuOS/Source#1758 (hf submitted/dma-overlong-vec: a 0-length vec turned
into a 64 KiB one). Left: "no more requests for owner" (Haiku #14869), seen once (t207 A).
VM 109 (x86_gcc2h, AHCI scratch disk), trfs (pwrite+fsync / msync / ftruncate on 4 files), both on plain main 76688df9fd and with
the page-writer fix, thread "scsi scheduler 1":
- PANIC: no more requests for owner ... in IOSchedulerSimple::_Scheduler() (main, t207 A, ~40 s in). Haiku ticket #14869 (open).
- ASSERT dma_resources.cpp:656 in DMAResource::TranslateNext() partial-end-write check (t205 B). Suspected: _AddBounceBuffer()
  joins the bounce segment onto a data vec that ends at the bounce buffer, so the "last vec is bounce" assumption and the
  block-cut decision after it are wrong. Same code in Haiku master. Not seen on x86_64 VM 108 (t203) or the laptop.
Next: reproduce each with tracing (vec list at the ASSERT; owner state at the panic), then fix. Evidence: hf
submitted/page-writer-truncated-transfer/evidence/t205-*, t207-*.
