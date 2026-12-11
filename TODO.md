# Known issues, not started

Found while testing other fixes. No patch yet.

## App audits: StyledEdit, Expander, CodyCam (2026-12-10, app-audits/README.md)
codycam-settings-window, stylededit-find-window, stylededit-message-leaks submitted as #1178, #1179, #1180. expander-gz-rule #1192 and expander-settings #1193 submitted. expander-output #1195 submitted. netaddress-service-port #1197 merged. codycam-sftp #1198 merged. codycam-ftp-reply #1199 submitted. App audit fixes done (rest: minor code-reading findings in app-audits/README.md).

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
 2. Package Kit: .hpkg / .hpkr readers (packagefs mounts them in the kernel; pkgman reads downloaded repos).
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
Tools: own harnesses like fuzz.cpp first (gcc2-buildable); check whether a coverage-guided fuzzer (libFuzzer/AFL++
with sanitizers) builds for x86_64 RenkuOS for targets 1, 2, 6 and 8, or run those parsers on Linux via the
host build tools where they compile there (hpkg, BMessage format, driver_settings).
## NVMM Haiku-glue audit (requested 2026-12-10; 5 PRs submitted 2026-12-11: #1223-#1227)
Record: nvmm-audit/README.md (findings), nvmm-audit/performance.md (bottlenecks), nvmm-audit/results/.
Submitted (submitted/nvmm-*), merge order matters (#1223 before #1227):
- #1223 nvmm-cpuid-hide-crystal: guest APIC timer storm (CPUID leaf 0x15) - big real-guest speedup. FIRST.
- #1224 nvmm-vmobj-map-lock-order: unkillable deadlock (any app can trigger).
- #1225 nvmm-vmspace-destroy-leak: ~4.3 pages + heap per destroyed machine.
- #1226 nvmm-fpu-without-xsave: panic on CPUs without XSAVE (simulated test).
- #1227 nvmm-return-on-signals: Haiku 9541654f92 cherry-pick. Only AFTER cpuid-hide-crystal (alone it halves guest speed).
Haiku 9708742299 not needed (RenkuOS fixed the race in 75322b3ca0, #148).
- #1234 nvmm-user-copy-order (finding 6): every NVMM user-memory copy went the wrong way (kernel heap/stack
leak to user space; CPUID masks/exits, TPR exits, NVMM_CTL_MACH_INFO never worked). Submitted 2026-12-11.
Not for submission alone: nvmm-ept-flush-reset (correct, no measurable effect).
Later (performance.md): x86_cstates latency-aware state choice (core; 56 us -> 5.5 us wakeups when blocked);
runtime_loader __tls_get_addr fast path (8.6 ns extra per access); nvmm_vcpu_stop() (NetBSD libnvmm v2) so
QEMU kicks vCPUs without signals; os_ipi_kickall() to only the machine's CPUs; 2 MB EPT pages; BFS small-append
cost (2.7 us). Robustness PR from the code-read list in README (unchecked allocations, new/free mismatch, etc.).
From kvm-unit-tests (README "Second round"): libnvmm emulator has no ADD (a guest ADD on device memory aborts
QEMU); unknown MSRs read 0 instead of #GP; s3 test fails because libnvmm is v1 (no nvmm_vcpu_stop): QEMU re-enters the guest after a stop request (README).
Tools kept: nvmm-audit/test/dfly-port (calc-vm, toyvirt, smallkern), cpuidmask.c, kut.sh (kvm-unit-tests runner).
Laptop: restored 15:13 (original haiku 2027-18, no override, no debug_server rule); qemu 8.2.2 left installed;
~/nvmm workspace kept (kvm-unit-tests in ~/nvmm/kut, demo port in ~/nvmm/dfly).


## libnetapi audit (requested 2026-12-10)
Full code audit of src/kits/network/libnetapi (BNetAddress/BNetEndpoint/BNetBuffer R5 API, BUrl, BNetworkAddress,
BNetworkInterface/Roster/Device, NetworkSettings, BSecureSocket/BSocket/BDatagramSocket, BHttp* / services kit if
in-tree). Found so far: BNetAddress::SetTo(host, proto, service) double byte swap (#1197); NetAddressTest
sizeof==52 check fails on 64-bit (32-bit R5 size). Same method as app audits: read, test on VM 108, check upstream.
AUDIT DONE 2026-12-10: libnetapi-audit/README.md. 13 bugs confirmed by test, 2 upstream Haiku fixes missing
(e6705d2831 DNS cache expiry; ReadExactly part of 54e0bf0d0b), ~15 code-read findings. (BUrl and the services
kit are not in libnetapi any more; not audited.)
ALL SUBMITTED 2026-12-11: #1204 (tcp shutdown wake, needed by #1205) and #1205-#1219 (rows in submitted/README.md).
Still open, both waiting on merges:
 - #1219 is stacked on #1205: when #1205 merges, rebase onto main from the fork head, force-push with a lease.
 - Resolver cache MoveItem(i, CountItems()) one-liner (cache is FIFO, not LRU): waits until #1211 merges.

## Media Kit: audio encoding fails with every encoder (ffmpeg add-on)

Seen 2026-12-10 on VM 108 (RenkuOS main 4fc9da25f, FFmpeg 6.1 / libavcodec 60.31) during the MediaConverter
audit. A 16-bit PCM WAV (mediaconverter-audit/mkwav.c) converted to WAV/raw audio gives "Error writing audio
frames: General system error" and a 78-byte file; Matroska FLAC/raw the same; Matroska AC-3 "Initialization
failed". mcgen (BMediaFile writer, no MediaConverter) fails the same way. Suspect AVCodecEncoder::_EncodeAudio():
avcodec_send_frame() returns an error; the AVFrame has nb_samples/data but no format, ch_layout or sample_rate.
Not investigated. Blocks hold/mediaconverter-default-codecs and end-to-end tests of MediaConverter's audio paths.
Upstream (checked 2026-12-10): not fixed. AVCodecEncoder.cpp and AVFormatWriter.cpp are byte-identical in haiku/haiku
master 91410713bc and RenkuOS main, and all of upstream's 2026 ffmpeg fixes are in RenkuOS. Known upstream as Trac
#9616 (open, 2013: MediaConverter OGG/MP3 output gives a few-KB file) and #18233 (open, pulkomandy: AVFormatWriter
builds the AVStream by hand and never gets the encoder's codec parameters via avcodec_parameters_from_context, so
"several of the encoding formats" fail). The only open Gerrit changes on the encoder are 12985 (video aspect ratio)
and 10830 (ffmpeg 8 build), and neither touches audio. Cite #9616/#18233 in any fix.
2026-12-10 investigated. Root cause of the "General system error": av_frame_unref() clears the frame's format and
channel layout, and avcodec_send_frame() then cannot copy the samples (EINVAL). Fixed in merged/ffmpeg-audio-frame-format/ (PR #1153)
: raw audio (WAV, Matroska) and FLAC (WAV, AVI) now work. Format x encoder matrix:
mediaconverter-audit/results/aenc-matrix.txt. Still broken, each a separate change, in suggested order:
 1. [FIXED: PR #1154 (merged/ffmpeg-audio-planar), depends on #1153: AC-3 works; AAC then blocked by 3.] Planar-only encoders (AAC, AC-3, and Vorbis/MP3/Opus if offered): AVFormatWriter's sample format switch has no
    planar cases -> B_MEDIA_BAD_FORMAT -> "Initialization failed". Needs: accept planar formats and deinterleave
    in AVCodecEncoder (or use libswresample).
 2. No encoder drain at the end: BMediaTrack::Flush() calls only the writer; the FIFO remainder and the encoder's
    delayed packets are lost (FLAC: up to 2 blocks; also video encoders with delay). Needs a Media Kit path from
    Flush()/Close() to the encoder (Encoder::Perform or similar) and a real drain (send NULL frame, receive all).
    FIXED 2026-12-10 in PR #1157 (hf submitted/ffmpeg-encoder-drain): Encoder::Flush() from
    BMediaTrack::Flush()/BMediaFile::CloseFile(); AC-3/AAC complete, FLAC written complete (reader: 2b).
 3. #18233: avformat_write_header() runs in CommitHeader() before the encoder opens its codec, so containers that
    need codec header data (FLAC in Matroska/Ogg, AAC in Matroska/MP4) fail. Needs codec open before the header and
    a way to pass extradata to the writer (StreamCookie::AddTrackInfo() is a stub).
    FIXED 2026-12-10 in PR #1156 (hf merged/ffmpeg-codec-header): FLAC in Matroska/Ogg and AAC
    in Matroska work. AAC in MPEG is an FFmpeg muxer limit (mpeg-ps takes no AAC).
 2b. Decoder side (found 2026-12-10 while testing the drain): AVCodecDecoder never drains FFmpeg's audio decoder
    at the end of the stream (_DecodeNextAudioFrameChunk returns B_LAST_BUFFER_ERROR from
    _LoadNextChunkIfNeededAndAssignStartTime without avcodec_send_packet(NULL)). Frame-threaded decoders hold
    frames back, so FLAC loses its last frame on reading (file has 20 FLAC frames incl. a 648-sample last one,
    reader returns 19 x 4608 = 87552 of 88200; a 0.01 s FLAC file reads as no audio). AC-3/AAC decoders are not
    frame-threaded and read complete. Fix: at the end of chunks send a NULL packet once and receive until EOF.
    Check the video path the same way.
    FIXED 2026-12-10 in PR #1159 (hf submitted/ffmpeg-decoder-drain), which needs PR #1158 (ChunkCache returned
    B_NO_MEMORY instead of B_LAST_BUFFER_ERROR at the end of a stream when its cache was empty).
 4. Minor: one avcodec_receive_packet() per sent frame; writer offers FLAC for dv/mpg muxers that reject it;
    AVI + FLAC writes ~1 MB of zeros after idx1.
    2026-12-10: AVI + FLAC FIXED in PR #1160 (hf submitted/ffmpeg-audio-frame-size; writer never set codecpar->frame_size,
    AVI muxer filled gaps with one empty chunk per sample). (a) one receive per send: no encoder offered returns
    more than one packet per frame - left. (b) avformat_query_codec() cannot tell for dv/mpeg/ogg (returns
    "unknown"), so filtering needs a per-muxer table or a plugin API writer query - left; the error shows at the
    first write.

## Media Kit: check whether the audio PRs help or resolve Haiku Trac #9616 and #14330 (user request, 2026-12-10)

After #1153 (frame format), #1154 (planar formats) and the codec header data change (#18233, branch
ffmpeg-codec-header) are in, re-test both tickets on RenkuOS and note the result (and comment upstream if useful).
- #9616 "MediaConverter doesn't convert to OGG or MP3 and converts to WAV with video": FLAC in Ogg works with
  the header data change (tested 2026-12-10). Still to check: no Vorbis or MP3 encoder is offered at all (the
  FFmpeg build or EncoderTable may lack them; native vorbis is experimental); the "WAV with video" part
  (does MediaConverter write a video track into WAV, or does the reader show one?).
- #14330 "Mediaconverter: sometimes creates two tracks" (convert, change the output format, convert again; also
  BeScreenCapture): no obvious link to these changes. Try to reproduce with mcrun.sh (two conversions in one
  MediaConverter session with different formats) on main and with the PRs.
  2026-12-10 CHECKED, see mediaconverter-audit/trac-checks.md. #14330: not reproduced (stock or patched, 7 format
  changes in one session, always 1 or 2 tracks); suggest asking the reporter for a sample. #9616: Vorbis/MP3/Opus
  encoders exist in the system FFmpeg but EncoderTable offers none (follow-up: add them); WAV and "Ogg Audio" still
  offer video codecs and then fail (follow-up: get_next_encoder() honours B_KNOWS_ENCODED_VIDEO/AUDIO, and fix the
  audio/ogg muxer flags); Matroska playability elsewhere fixed by #1156.
  2026-12-10: submitted as PR #1163 media-encoder-file-kinds (WAV/Ogg Audio no longer offer video; independent) and
  PR #1164 ffmpeg-lossy-audio (Vorbis + MP3, MP3 files writable; on #1160). Left: Opus (needs resampling to 48 kHz),
  Theora in Ogg Video (video encoders don't pass their codec header), MP3 in AVI (family).
  2026-12-10: video codec header submitted as PR #1165 (ffmpeg-video-codec-header) (Theora in ogv/mkv/avi; on #1164).

## MediaConverter: check whether Haiku Trac #11657 is still an issue (user request, 2026-12-10)

#11657 "MediaConverter could use more CPU cores" (open, Applications/MediaConverter). Check whether it still
applies on RenkuOS: the ffmpeg add-on enabled multi-threaded decoding in 2024 (1f09e28c68), but encoding
threads (AVCodecContext thread_count/thread_type in AVCodecEncoder) and MediaConverter itself (one converter
thread, one file at a time) may still use a single core. Measure CPU use during a conversion on the laptop
(4 cores) before changing anything.
2026-12-10 CHECKED (laptop, stock): still applies - see mediaconverter-audit/trac-checks.md. Encoding 1.00 CPU of
8; a MediaConverter conversion 1.05 CPUs; a 4-file batch runs serially (4x time); 4 parallel encodes give ~3.4x
throughput. AVCodecEncoder never sets thread_count (FFmpeg default 1; #11212's closure reason is wrong).
Options: (a) encoder thread_count/thread_type (video, every app), (b) parallel files in MediaConverter.
2026-12-10 (a) submitted as PR #1168 (ffmpeg-encoder-threads) (slice threads; 1.3-1.5x faster, same quality; MJPEG
+12-16% size). (b) parallel files in MediaConverter still open; also possible: threaded color conversion (sws).

## Media Kit: update the system FFmpeg to the latest release (user request, 2026-12-10)
2026-12-10: test coverage reviewed first (media-test-coverage.md): the suite covers encoding and MediaConverter
well but not decoding real-world files, seeking, timing/metadata, damaged files or MediaPlayer, and has no
baseline/compare. Proposed: differential harness + FATE corpus + crash catching before the update.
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
- Do it together with the audio-encoding entry above. #18233 (the writer should get its stream parameters from the
  encoder with avcodec_parameters_from_context) is the same kind of API work.
Needs: a HaikuPorts recipe or package for the new FFmpeg (both Tier 1 targets: x86_64 primary, x86_gcc2 secondary
x86); a build-package bump in the repositories files; tests that decode and encode on both targets with MediaPlayer
and MediaConverter (hf mediaconverter-audit tools: mcgen, mcprobe, mcrun.sh); and checking other users of the
FFmpeg libraries in the image (packages linked against ffmpeg6).

## MediaPlayer: a second video stream is selected but not shown

Seen 2026-12-09 on the laptop, RenkuOS main 4fc9da25f (stock MediaPlayer and with the
mediaplayer-video-track-size fix). green2.mkv: stream 0 320x240 testsrc, stream 1 640x480 green
(made with ffmpeg on VM 101, recipe in mediaplayer-audit/STATUS). Video > Track 2 (mpsend 10001):
the log shows a new MediaTrackVideoSupplier (_SwitchFormat), but the picture keeps showing stream 0.
Not investigated: BMediaTrack index vs. stream mapping in the ffmpeg reader, or the producer/proxy
keeping the old supplier's frames. Needed to runtime-test the decoded path of the track-size fix.

## net_server: deadlock when the interface profile changes during DHCP

FIXED 2026-12-09: patch in net-server-dhcp-deadlock/ (submitted as PR 1130; hf submitted/net-server-dhcp-deadlock).

Seen 2026-11-30 on the Proxmox VM, RenkuOS main c8667a33. Stock and
patched net_server (net-server-reapply-gateway) both hang the same way;
stock 3 of 3, so it is not caused by that patch.

Repro (VM, net_server running):

1. Static IPv4 profile in /boot/system/settings/network/interfaces.
2. Rewrite the file with a static profile without a gateway, wait ~6 s.
3. Rewrite it with a DHCP profile (`address inet { auto_config true }`).
4. net_server stops answering: no DHCP packets are sent, later settings
   changes are ignored, `hey` to it hangs. The address stays, so SSH works.

Backtraces (Debugger -c --team, over ssh -tt):

- main thread: MessageReceived -> _ConfigureInterfacesFromSettings ->
  _ConfigureInterface -> _QuitLooperForDevice -> BLooper::Quit(), waiting
  for the autoconfig looper thread.
- autoconfig looper ("/dev/net/virtio/0"): ~AutoconfigLooper ->
  _RemoveClient -> ~DHCPClient, waiting for the negotiator thread.
- "DHCP negotiator": DHCPClient::_Negotiate -> BMessenger::SendMessage()
  with a reply, to the main thread, which never answers.

Each settings update calls _QuitLooperForDevice() for a non-auto-configured
message, so a second update while DHCP is still starting is enough.
A fix has to break the cycle without losing what _Negotiate() uses the
reply for (configuring the interface and the resolver).

Note: `Debugger -s` (save report) kills the team when it exits; use the
CLI and answer "r" (resume) at quit.

Analysis (2026-12-09, RenkuOS main c15bc09d63; code unchanged since c8667a33):

- The cycle comes from Haiku 39c7c29e69 (2025-11-27, "Run DHCP negotiation
  on a separate thread to fix hangs", fixes #18037), imported unchanged.
- DHCPClient::_Negotiate() runs with the AutoconfigLooper locked (it only
  unlocks around recvfrom()) and ends with two synchronous
  Target().SendMessage(..., &reply) calls to the NetServer looper.
- ~DHCPClient sets fNegotiateThread = -1 and waits for the thread, but the
  success path of _Negotiate() never checks fNegotiateThread (only the
  failure path does), so a negotiator that was in recvfrom() goes on to the
  synchronous sends while the main thread waits in BLooper::Quit().
- Second form of the same cycle: if the negotiator is already in
  SendMessage() (looper locked), the main thread blocks in Lock() in
  _QuitLooperForDevice() instead of Quit(). Checking fNegotiateThread alone
  does not fix this one.
- Fix direction: no synchronous reply to the NetServer looper from the
  negotiator. Send kMsgConfigureInterface / kMsgConfigureResolver with the
  DHCPClient as reply handler and set fStatus in MessageReceived, and skip
  them when fNegotiateThread == -1. Destructor's lease release uses fStatus,
  so set it to B_OK only on the configure reply.
- Upstream: Haiku ticket #11396 ("[Network] hangs after clicking Renegotiate
  several times", open, R1.1) is the pre-2025 form (looper locked in
  negotiation, main in _QuitLooperForDevice). No Haiku master or Gerrit
  change after 39c7c29e69 touches it (open net_server changes: 8908, 7259,
  7637, 7286; none relevant).
- RenkuOS: no merged or open PR fixes it. Related open PRs:
  #947 (IPv6 SLAAC/DHCPv6) adds _QuitLooperForDevice() to
  _DisableInterface() and _RemoveInterface() (more ways to hit it) and an
  async withdrawal message in ~DHCPClient (harmless); a fix conflicts with
  its DHCPClient.cpp hunks. #945 rewrites _ConfigureInterface() (conflict,
  keeps the _QuitLooperForDevice call). #1059 (virtio_net link state)
  makes link-down removals reachable on the VM, but that path runs
  ~DHCPClient on the looper thread with main free, so it does not deadlock.
  Merged #794 / 106115498c and #881 do not touch the path.

## net_server: no address at boot, one CPU at 100%

Seen once on 2026-11-30 on the VM with the udp-unicast-enqueue overlay.
DHCP_OFFER and DHCP_ACK were received, then "DHCP status = Bad port ID",
a retry, and net_server spun. Restarting net_server 10 times did not
reproduce it. Probably not the deadlock above: that one leaves the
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
/fstest (stock bfs; load started by another session), then extended
to 9 h overnight (to 2026-12-05 06:40): 12 h in all, 0 XHCI errors, no
stall. Same physical port as 12-01 (hub 2 port 17, SuperSpeed, bus node
/dev/bus/usb/0/17); only the disk node changed (usb/7 -> usb/0). So the
fsstall + dd load alone does not trigger it; 12-01 also had the fsync
patch and more concurrent fsync-heavy I/O. Not reproduced; left open.

## BFS: panic after a journal write error ("last transaction still open")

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
Not caused by the fsync patch (module was bfsfsync, but fsstall never
calls fsync; this path is unchanged stock code).

## BFS: index B+trees corrupted when the disk fills up

Found 2026-12-02 in full-disk soaks (60 min, 16 fsload workers + bulk
create/delete, 64 MiB left free) on both test VMs. Stock BFS (renamed
module, RenkuOS 55c23a13) does it too, every run: checkfs reports
"last_modified (inode = 4294), invalid b+tree", syslog has dozens of
"Could not find value in index "last_modified"/"size"!" and
"Oh no, value ... not found in fragments of node ...". Files and data
verify fine; only the indices break. Likely: index updates that fail with
B_DEVICE_FULL (B+tree node allocation) leave the tree or the in-memory
state out of step with the aborted transaction. Evidence on the 32-bit VM
(192.168.250.136): ~/t15585/crash/evidence/soak-bfsstock-full; repro:
~/t15585/crash/soak.sh bfsstock 60 16 64.

## BFS: stale data from deleted files after a crash

Found 2026-12-01 in crash tests for #15585 (fsload harness): a file
written shortly before a crash can come back with blocks holding old
contents of deleted files. Metadata is journaled, file data is written in
place with no ordering against the transaction that allocated the blocks,
so after replay the file owns blocks whose new data never reached the
disk. Privacy issue as well as corruption. bfs-fsync-durable (deferred
frees) only stops freed blocks from being reused before the free is
logged; it does not order new data before the allocating transaction.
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
updated. Evidence: hf/submitted/bfs-index-enospc/evidence-vm108-resetctl-stock.txt.

## IPv6 multicast (found 2026-12-08 during PR 802 v2 review)
- ipv6_protocol never calls multicast_filter.ClearStates(): groups of a closed IPv6 socket stay in
  sMulticastState, so later IPv6 multicast to that group walks a freed socket (use-after-free).
- ipv6_delta_membership(index) leaks the get_interface() reference on every join/leave (IPv4 fixed by #971).
- IPV6_MULTICAST_IF releases under no lock but stores without sMulticastGroupsLock; setsockopt joins take no lock.
- Same deliver_multicast first_protocol walk as IPv4 (close-while-joined crash) once states are cleared.
- Plan: one IPv6 PR mirroring #971 + PR 802 + udp-free-multicast, after those merge.
## Interface not freed under a multicast flood (no multicast sockets)
- 1 of 4 flood-only runs on main (VM 108, 2026-12-08): removed virtio interface never torn down, re-add fails
  "General system error", network lost. Not group references. Investigate later (buffers holding
  interface_address refs?).
- Clue (C5/F2/B6 syslogs): failing runs log exactly one 'virtio_net: acquire_sem(rxDone) failed (Bad semaphore ID)'
  (device closed) and then no teardown; later deletes have no effect, joins keep working. Removal gets stuck after
  the device close. Next: Alt+SysRq+D via Proxmox sendkey + vga=std screenshot (snap108.sh) for thread backtraces.
## app_server: scaled bitmaps wider than 16384 px drawn wrong (found 2026-12-08, ShowImage large images)
- DrawBitmapBilinear.h FilterInfo::index is uint16 (and the byte index *4 is stored in it); DrawBitmapNearestNeighbor.h
  xIndices/yIndices uint16; painter_bilinear_scale.nasm reads WORD index (32-bit x86 only). Visible as a vertical seam/black
  gap in ShowImage for 19006/21329-px-wide bitmaps. Fix: widen to uint32 + nasm movzx->mov. Test on VM 108 (app_server
  swap restarts the desktop); app_server needs libbe built (VM 108 tree: libiconv build error).
## ShowImage: unreproduced crash while rotating a 2 GB bitmap (2026-12-08)
- merged/showimage-large-images/crash-rotate-unrelated.report: filter threads segfault, app thread in
  SelectionBox::Draw without the lock. User clicked rotate while the test script quit/relaunched ShowImage. 3 targeted
  repro runs clean. Candidate cause: ImageCache purge race (submitted/showimage-cache-race, PR 1118).
## ShowImage open/next timing (measured 2026-12-09, laptop i7-7700HQ, libjpeg-turbo 3.1.4.1, files in cache)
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

## Build: look into making compiles faster

First pass 2026-12-09: see build-speed/STATUS (kernel builds in 25 s; OS overhead ~14%: runtime_loader eager binding with SysV hash, malloc locks, exec faults; jam fixed 3.6 s).
PAUSED 2026-12-09 (user: save for later). Full build profiled too; next step when resumed: candidate 1 (relink cc1 with GNU hash / local binding, measure on the laptop; tree ~/t15585/benchsrc kept).

Requested 2026-12-09. Look for ways to speed up RenkuOS builds on the test
machines (VM 108/109, laptop), for instance the kernel if it matters:
jam -j level vs CPU count, ccache or similar, precompiled headers, -O level
and debug info for test builds, generated/ on a faster disk or tmpfs, and
where the time actually goes (measure a clean and an incremental kernel
build first). Not started.

## mlock() on MAP_PRIVATE file mappings still panics (found 2026-12-11, PR 1088 review)
PR 1088 stops lock_memory_etc() wiring file pages of shared mappings; the
MAP_PRIVATE route (copy-on-write file pages) still panics on stock and with
1088 under src/tests/system/kernel/mlock_truncate_race_test.c private mode
(VM 108: WiredCount panic, once a GPF in vm_area_get_locked_cache). 1088's
vm.cpp comment marks it TODO. Separate fix and PR; stress-test like BFS.

## Laptop .130 went off the network 2026-12-10 ~21:58
During a jam build check (no -q). ping: host unreachable. Needs a physical
look/reboot; then rerun the x86_64 build checks for PRs 1080 (unrelated
-Werror in Slab.cpp/stringlist.c on that clone) and the tcp shutdown branch.
