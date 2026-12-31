# Work not started yet

Only work nobody has looked at yet: no investigation, measurement, code reading or repro attempt so far.
Once work starts on an item, move it to IN-PROGRESS.md. Finished work is not listed here.

## Haiku tickets to look at (user request, 2026-12-10)
For each: does RenkuOS have the bug, and has Haiku fixed it since. dev.haiku-os.org blocks automated
fetches, so the ticket text has to come from the user (paste) or a browser.
- #18139 https://dev.haiku-os.org/ticket/18139
- #18165 https://dev.haiku-os.org/ticket/18165
- #7995 https://dev.haiku-os.org/ticket/7995
- #16635 https://dev.haiku-os.org/ticket/16635
- #13411 https://dev.haiku-os.org/ticket/13411

## Fuzzing: targets not started (user request, 2026-12-10)
Method for each: a seeded, reproducible harness that keeps failing inputs; guarded heap
(LD_PRELOAD=libroot_debug.so MALLOC_DEBUG=g) for userland; VM snapshots and KDL capture for kernel
targets; run on x86_64 and VM 109 (gcc2 + x86 secondary). Each bug found gets its own small fix.
In priority order:
1. File systems from crafted disk images: FAT, ext2, ISO9660/UDF, NTFS; attribute, index and query
   parsing. Mounted on a scratch VM or USB disk, never a boot disk.
2. Syscalls and ioctls with random arguments from an unprivileged team: network sockets, /dev/misc,
   the tty layer first.
3. Network stack: malformed IPv4/IPv6/TCP/UDP/ICMP packets (raw sockets from VM 101), DHCP and DNS
   replies (net_server, resolver), ARP/NDP.
4. Media: ffmpeg extractor/decoder add-ons and the Translators (PNG, JPEG, GIF, BMP, TIFF, WebP...)
   through BTranslationUtils and BMediaFile.
5. runtime_loader ELF parsing, resource files (BResources), fonts (FreeType in app_server: VM only).
6. Text formats: driver_settings, BUrl, network/services settings, Terminal escape sequences,
   Expander archives.
7. Kernel NFSv4 client: crafted server replies (RPC/XDR, attribute lists, string and opaque lengths,
   readdir entries) from a fake server on VM 101.
8. HTTP response parsing in libnetservices/libnetservices2 from a malicious server (status line,
   headers, chunked encoding, content length, redirects, cookies, decompression).
Also check whether libFuzzer or AFL++ builds for x86_64 RenkuOS (targets 4 and 6), or run those
parsers on Linux through the host build tools.

## Headless boot: what is missing (user request, 2026-12-13)
Today a command-line-only boot needs a user_launch override file (notes: memory renkuos-headless-boot).
- A supported console-only boot option (boot menu or kernel option; launch_daemon reads safemode
  settings) with a target that starts consoled instead of the app_server and the desktop.
- A login prompt on the serial port (getty-like service for /dev/ports/pc_serial0).
- consoled keyboard hotplug: keyboards are found once at start, so one plugged in later never works.
- hey, clipboard, version and setvolume need the app_server (plain BApplication): make them work
  without it.

## PCIe hotplug: devices added while running (user request, 2026-12-29)
PCI devices are only found at boot. The pci bus manager knows the hot-plug capability by name, but
nothing in it adds or removes a device later.
- Seen on a Dell XPS 15 9560: the USB-C port sits behind a Thunderbolt chip (bridges 8086:1576, USB
  controller 8086:15b5, under root port 0:29.6). The chip is only on the PCI bus if something is
  plugged into the port when the laptop starts. An adapter plugged in later is not noticed at all.
- Not looked at: how the chip shows up (PCIe slot interrupts or ACPI notifications), and what is
  needed for bus numbers, bridge windows, driver attach and removal. The firmware already leaves bus
  numbers 6 to 62 and memory windows for this port.
- Related, merged: #1043 (xhci with a controller that left the bus), #1013 and #1021 (bridge bus
  numbers and windows).
- Plan for later (user decision 2026-12-30: port the PCI and network parts from air/OS, leave its USB4
  driver out; not started, not claimed). air/OS is airos-works/haiku, author jmgasper, MIT license:
  - e029b90633 (2026-11-04): only the pci bus manager parts and headers/private/drivers/pci_hotplug.h.
    The rest of that commit is the USB4 driver.
  - c12e6f6975 (2026-11-04): only pci_hotplug.cpp (prefetchable bridge windows kept apart).
  - e6cc474e67 (2026-12-16): a thread that watches the hot-plug ports, for machines where the firmware
    runs Thunderbolt; freebsd_network lets removed cards go and attaches new ones; devfs/legacy_drivers.
  - 3bebb2cb08 (2026-12-17): bridge windows are given back after a removal, faster return of a card.
  Tested by its author with an e1000e in QEMU (q35) and a ThinkPad X12 with a Thunderbolt dock.
- Searched 2026-12-30: nobody works on this in RenkuOS (PRs, issues, main) or, as far as found, in Haiku
  (open: ticket #12889, unfinished change 6773 from 2023). R5OS only uses the window code at boot (its
  PR #5276). Search again before starting.
- First steps: (1) does the root port 0:29.6 of the Dell report a hot-plug capable slot? The air/OS code
  ignores ports that don't. Read only. (2) Compare the air/OS pci.cpp/pci.h with main: ours has its own
  suspend code (a65167ed43) and bridge repairs (#1013, #1021). main has no devfs_probe_new_hardware().
  (3) QEMU q35: plug and pull an e1000e, x86_64 and x86_gcc2h, then the Dell.
- Not covered by the port as far as known: pulling NVMe drives or graphics cards. Needs its own tests.
- Open PRs in the same files: #2410 (pci.cpp, pci.h), #2260 (devfs.cpp), #2053 (freebsd_network
  device.c), #1553 (device_hooks.c).
- Ported commits keep their author and need the Ported-from + Ported-from-license trailers.

## MediaPlayer: follow a change of video size (Haiku #20456, user request, 2026-12-13)
When the video size changes (another video track, a cover image, or a stream that changes size
mid-file), reallocate the buffers at the new size and resize the window instead of showing a clipped
or black-padded picture. Read the ticket first (user paste) and check whether Haiku has done it.

## DriveSetup: keyboard leftovers (user request, 2026-12-21)
- The first Down in the disk list selects row 2, not row 1 (BColumnListView, shared library). On a
  machine with the boot disk in row 2 this makes the boot disk the target.
- After Create the list has no selection.
- No key opens the list's context menu (its items are all in the Partition menu).

## ShowImage: clear load error messages (user request, 2026-12-09)
ShowImageWindow::_LoadError shows only strerror_l(status), e.g. "Invalid argument" for a missing file
or a too-large picture, and no file name. Map the common codes (not found, unsupported, too large or
out of memory, I/O error, permission) to clear, localized messages with the file name.

## Kernel RNG: replace Yarrow with ChaCha20 (saved for later, user 2026-12-12)
Notes: pqc-review/STATUS ("RNG note").

## stress-ng: update to the latest release and re-run everything (user plan, 2026-12-07)
The runs used stress-ng 0.21.04. Update to the newest release (newer stressors), re-run every category on
x86_64 and VM 109, and treat failures as before (own fix each, presented together). Also lift upstream
stress-ng's __HAIKU__ exceptions that RenkuOS no longer needs (e.g. the chroot long-path EINVAL case).

## Missing POSIX features found by stress-ng (feature-gaps.md, user plan, 2026-12-07)
Implement after the stress-ng batch: RLIMIT_FSIZE (SIGXFSZ/EFBIG), RLIMIT_AS, RLIMIT_MEMLOCK, tcflow() and
IXON output flow control on ttys. Details, standards and other OSes per gap in feature-gaps.md.


## packetdrill: run FreeBSD's tcp-testsuite (user decision 2026-12-25: later, not queued)
freebsd-net/tcp-testsuite is a separate set of packetdrill scripts, written for the nplab packetdrill fork our port is
based on (packetdrill/port/renkuos-port-on-nplab-be0a3b9.diff). No run on RenkuOS is recorded; only the 19 bundled tests/bsd
scripts were. Start after the open packetdrill items in IN-PROGRESS.md. Expect many failures that are not bugs:
FreeBSD window values, no TCP_INFO (entry below), initial window. Sort them as in packetdrill/UNSUPPORTED.md, and run
the same scripts on Linux or FreeBSD as the reference. Needs VM 110 (client) and VM 101 (wire server).

## TCP: getsockopt(TCP_INFO) (user decision 2026-12-23: TODO, not queued)
RenkuOS has no TCP_INFO, so packetdrill scripts that read the stack's TCP state stop at "can't find getsockopt
to get TCP info" (2 of the 19 BSD-suite scripts so far, and most Linux-tree scripts). Also useful for a stall
diagnostic tool and for ported software that reports RTT/cwnd/retransmits (iperf3, nginx $tcpinfo_rtt).
TCPEndpoint already tracks state, MSS both ways, window scale, SRTT/RTTVAR, RTO, cwnd, ssthresh, dup-ACK count
and sequence numbers; GetOption() only answers TCP_NODELAY and TCP_MAXSEG. OPEN: model the struct on Linux or
FreeBSD (TBD; both share the same leading fields). Adds a struct + constant to headers/posix/netinet/tcp.h
(public ABI, REVIEW.md high-risk: ABI note, two approvals). Before coding: check RenkuOS PRs, Haiku, forks.


## WiFi: cherry-pick Haiku's iaxwifi200 and net80211 updates (user request, 2026-12-29)
Our iaxwifi200 is OpenBSD if_iwx.c 1.198 (2026-02-17), Haiku's is 1.230 (2026-09-19). idualwifi7260 is already current.
- Haiku commits: ba3547aace (net80211), fedd18fec6 (iaxwifi200, needs symbols from ba3547aace), 9b8a2c8356
  (PCI ID 0x4d40, needs both).
- All three were in the weekly import #2365, closed unmerged by KevinAdams05 on 2026-12-28 without a comment. Ask there
  whether the import comes back in another PR before starting, and check for a newer import PR.
- Known from #2365: ieee80211_sae.c has no SPDX line, so the policy check fails until one (ISC) is added.
- Open PRs #598 and #599 (michaelspanier, roaming) change the same net80211 functions: repeat their roaming checks.
- net80211 is shared: test connect, roam and suspend on an iaxwifi200 card, plus one other OpenBSD WiFi card.
- Keep the fix from branch wifi-rx-buffer-low-memory (#2413, merged 2026-12-30): 1.230 still has that panic.

## Network: many long-lived connections at once, torrent-like load (user request, 2026-12-24)
Not tested yet. Our network tests so far are either many short connections (tcpchurn, listenstress,
stress-ng sock/sockmany) or a few fast streams (iperf3), almost all over loopback. A torrent client
instead keeps hundreds of slow two-way connections open for hours on a real NIC, runs UDP (DHT, uTP)
to many peers beside them, waits on all those sockets with poll/select, and writes pieces in random
order into large sparse files (BFS + file cache under network load; see ticket 15585 stalls).
1. Synthetic test first: one program on RenkuOS keeps 300-500 TCP connections to a peer for 1 h+,
   each sending and receiving at a slow, uneven rate, data checked on both ends; a UDP flood to many
   ports beside it; received data written at random offsets into a file on BFS. VMs and laptop,
   x86_64 and 32-bit. Peer: Ubuntu VM 101 (stays off until stress-ng is done or paused).
2. Then a real client (e.g. Transmission from HaikuDepot) downloading a large public Linux ISO on
   the laptop's real NIC; compare the published checksum, run checkfs after.
Before coding: check RenkuOS PRs, Haiku, forks for an existing test.

## General server readiness, after the BFS/disk fixes (user request, 2026-12-25)
What RenkuOS still needs to be a stable general server platform (not counting server apps).
Ordered by how badly each bites an unattended box. Items marked (unchecked) come from the Haiku
base and were not verified in the RenkuOS tree yet. Suggested first three: unattended panic
handling (dump + reboot + watchdog), a packet filter plus privilege separation for services, and
SCSI hot-plug in the bus manager.
1. Surviving failures unattended:
   - A panic drops into KDL and waits for a keyboard: want panic -> save a kernel dump -> reboot,
     and a tool to read the dump after.
   - No hardware watchdog driver (Intel TCO, IPMI watchdog), so a hard hang never recovers.
   - Machine-check / ECC error reporting (unchecked): log memory and CPU errors.
   - Out of memory: the system stalls instead of failing cleanly (memory-runaway-slow-disk); no
     OOM policy and no per-process limit (RLIMIT_AS in feature-gaps.md).
     Update 2026-12-30: main has an OOM killer since #1107, #1117 and #1754. Seen on hrev60072+4859 (VMs with
     1.5 and 2 GB): when the system thrashes it can end small programs, such as sshd (2.2 MB) and
     screen_blanker (3.5 to 4 MB), which frees next to nothing. It also reported
     1.4 to 1.9 GB left at that time. Not looked into; from the serial logs only (perf-scaling).
2. Storage beyond one disk:
   - No software RAID or volume manager (mirroring, LVM-like); only hardware RAID (ciss, mps).
   - BFS journals metadata only; stale data after a crash (bfs-stale-data-crash, parked: needs a
     redesign).
   - No SMART monitoring of failing disks.
   - SCSI bus manager has no device-removed notification: every storage driver works around it
     (seen in the mps port, #2051).
   - checkfs on large volumes; no snapshots for backups.
3. Security and multiple users:
   - In practice single-user: most things run as root, permissions are not enforced in many
     places, no privilege separation for services.
   - No packet filter / firewall and no NAT (unchecked).
   - Kernel RNG still Yarrow (see the ChaCha20 item above).
   - No containers or jails; no per-service resource controls.
4. Networking at server load:
   - IPv6 bugs (the laptop's repository failure; net-slaac-deadlock).
   - Not shown to scale to thousands of connections or 10 GbE (see the torrent-like load item).
   - No VLANs, link bonding or failover; TCP_INFO (item above).
   - No network bridge (user request 2026-12-30): virtual machines can't get their own address on the
     LAN, only NAT with forwarded ports. RenkuOS has tap interfaces (network/devices/tunnel) and
     cards can be set to promiscuous mode, but nothing joins a tap interface to a physical card.
     Checked by reading 2026-12-30: not in main, haiku/haiku or air/OS, and no PR or issue found in
     RenkuOS. Needed: a bridge device (address learning, broadcast and multicast to all ports), ways
     to configure it (ifconfig), and working tap support in QEMU (8.2.2 lists the tap backend, not
     tested here). Look also at whether a small userland bridge would do for test machines.
5. Remote operation:
   - Headless boot works (#1362, #1433); still missing: login on the serial console, a service
     manager that restarts crashed services (launch_daemon has weak restart/health handling),
     remote syslog (syslog-remote-forward) and log rotation, an NTP daemon that keeps time in
     sync, unattended pkgman updates with a rollback that needs no boot menu.
   - No IPMI driver (BMC sensors and event log).
6. Scaling with cores and RAM: coarse locks found by perf-scaling (VFS, network stack, page
   writer); no NUMA awareness (dual-socket servers such as the DL380 G6).
7. Proof: multi-day soak runs on server hardware (disk + network + memory load), power-cut tests
   (as for #1718), fuzzing of the network and file system entry points (fuzzing item above).
Before coding any of these: check RenkuOS PRs, Haiku, and the forks for existing work.

## Automatic crash reports (user request, 2026-12-30)

First two steps for "unattended panic" under general server readiness (item 1 there). Goal: no
photos of the screen and no serial recording for most kernel crashes. The crash path writes nothing
to a disk.

What main has (read 2026-12-30, 48171a5997): a panic's message and stack trace go into the 1 MB debug
syslog, which stays in memory over a warm restart; the boot loader recovers it (BIOS and EFI) and the
kernel writes it to /var/log/previous_syslog. On by default when KDEBUG_LEVEL_1 is set.

1. Automatic report, then restart:
   - On a panic, run a fixed set of KDL commands: stack traces of all CPUs, threads, held locks,
     memory, end of the syslog. Each one under the fault handler, with a limit on the output so that
     the 1 MB ring buffer does not lose the panic message.
   - Then restart (warm) after a set delay; any key stops the countdown and stays in KDL.
   - A setting in the kernel settings file: on for servers and test machines, off by default.
   - A second panic during the report has to go straight to the restart. Avoid endless restarts when
     the system panics on every boot.
2. Keep the reports and announce them:
   - previous_syslog is overwritten each time: write dated files to a crash folder, keep the last 10.
   - Only when the last session ended in a panic, not after each normal restart.
   - Notification after login; without a desktop, a line in the syslog.

Check first: PRs and issues again, haiku/haiku, R5OS and air/OS (only RenkuOS PRs and issues were
searched, briefly). Test that the memory survives a warm restart on the laptop, the DL380 G6 and the
VMs, 64-bit and 32-bit. A power cut or a hang that never reaches KDL is not covered.

## NVMM: stress test on the DL380 G6 (user request, 2026-12-30)

Is RenkuOS stable enough as a virtualization host? So far the server ran five test VMs for 7 hours with a
light load and no errors; that is not a soak. The tools exist (nvmm-audit/README.md, nvmm-audit/test), but
none of them ran on this server yet. In this order:
1. kvm-unit-tests (test/kut.sh), compared with the laptop results in the README. The Westmere CPUs are much
   older than the laptop's (no XSAVE), so differences are expected and need an explanation each.
2. nvstress and soak.sh for a few hours, with memory use before and after.
3. All five VMs busy for 24 hours or more (stress-ng, kernel builds), 64-bit and 32-bit guests, logging the
   server's free memory, syslog and every VM restart.
Steps 1 and 2 can crash or hang the whole server: ask every VM holder first, shut the VMs down properly
and record the serial console. Never kill -9 QEMU.

## NVMM: snapshots of a running VM (user request, 2026-12-30)

Snapshots work with the VM off (qemu-img, disk only). A snapshot with memory (savevm), saving a VM to
resume it later, and live migration are refused: "NVMM: Migration not supported".
Checked by reading, 2026-12-30:
- The refusal is in upstream QEMU, target/i386/nvmm/nvmm-all.c (8.2.2 and master), so it is not specific to
  the RenkuOS port. NetBSD and DragonFlyBSD use the same QEMU file.
- NVMM can already read and set a stopped vCPU's state (nvmm_vcpu_getstate/setstate).
- NVMM has no tracking of the guest pages that changed (no "dirty" anything in the driver or libnvmm). Live
  migration needs it; a snapshot that pauses the VM should not.
- The FPU state QEMU exchanges with NVMM is x87 and SSE only: check what happens to AVX registers.
Smallest first step: allow savevm/loadvm with the VM paused, in QEMU. Check that all state survives (MSRs,
TSC and timers, pending interrupts, AVX), with 64-bit and 32-bit guests and several vCPUs. This is QEMU
work: check upstream QEMU, NetBSD, DragonFlyBSD and HaikuPorts for existing patches first.
Also to try, no code needed: a disk-only snapshot of a running VM from the QEMU monitor. Restoring one is
like starting after a power cut.

## NVMM: fixes to take from DragonFlyBSD and NetBSD (user request, 2026-12-30)

Our NVMM comes from DragonFlyBSD, which follows the original author's version; NetBSD has diverged.
Compared by reading only, RenkuOS main 6c3e1ca650 against both trees on 2026-12-30. Nothing was reproduced.
Missing here, in DragonFlyBSD since December 2026:
- INVD (032af421): DragonFlyBSD skips the instruction. We have no case for that exit on VMX or SVM, so it
  goes to the "invalid exit" default, which probably stops the guest.
- CPUID 0x80000008 (e96fac46): DragonFlyBSD limits the physical address width it reports to NVMM_MAX_RAM.
  We pass the CPU's own width.
- Guest FPU handling (e296c7be): includes an FNINIT before the guest state is loaded, for AMD CPUs that do
  not restore the x87 error pointers (no RstrFpErrPtrs bit). Our SVM code has none. The thread switch does
  run FNINIT, so what is left should be only the x87 pointers of the VM's own QEMU process: low priority.
Missing here and in DragonFlyBSD, in NetBSD since 2021:
- A race-free way to stop a running vCPU without signals (comm->stop, 38b66353). Take the later race fix
  58d8a5ee with it. It changes the kernel and libnvmm interface, and QEMU has to use it. It might help with
  slow pauses of a VM: measure that first.
Before starting: look at DragonFlyBSD for newer syncs, and at the open NVMM PRs. #1751 (AVX for guests)
changes the same FPU code, and the irqchip series starting with #1709 changes how vCPUs are woken.
Offer the vCPU stop to DragonFlyBSD too.

## Data point: critical code with little churn in 10 years (user request, 2026-12-25)
Audit candidates: core components that nearly every boot, disk access or window uses, yet that barely
changed. Measured on RenkuOS main 501792db59 (2026-12-25), git history since 2016-12-25 (full history,
Haiku's included). Tree-wide commits (more than 300 files) are not counted. Only areas that already
existed in 2016. NIC drivers synced from FreeBSD and legacy hardware are left out. "L/KB" = lines
changed per KB of current source (busy core for comparison: BFS 19.7, kernel VM 27, VFS 15, TCP 18.7,
USB host controllers 24, NVMe 47).

| # | Area (under src/) | What depends on it | Commits | Lines | Size | L/KB |
|---|---|---|---|---|---|---|
| 1 | add-ons/kernel/bus_managers/ata | every IDE/legacy-SATA disk; VM 110 boots from it | 9 | 58 | 88 KB | 0.65 |
| 2 | kits/interface/textview_support | BTextView internals: every text field | 3 | 30 | 56 KB | 0.53 |
| 3 | kits/translation | Translation Kit: every image load/save | 11 | 96 | 90 KB | 1.06 |
| 4 | kits/interface/layouter | layout engine in every window | 4 | 79 | 71 KB | 1.11 |
| 5 | add-ons/kernel/partitioning_systems/session | CD/DVD sessions, booting from ISO | 7 | 54 | 54 KB | 0.98 |
| 6 | add-ons/kernel/file_systems/packagefs/indices + volume | packagefs mounts the system at boot | 31 | 423 | 135 KB | 2.3-3.6 |
| 7 | kits/package/hpkg | .hpkg reader (packagefs, pkgman, boot loader) | 35 | 632 | 254 KB | 2.49 |
| 8 | kits/storage/mime | MIME database | 18 | 561 | 175 KB | 3.20 |
| 9 | system/boot/loader/file_systems | boot loader's BFS and packagefs readers | 27 | 547 | 137 KB | 3.99 |
| 10 | system/kernel/disk_device_manager + kits/storage/disk_device | partitions, mounting | 50 | 1881 | 350 KB | 4.0-7.0 |
| 11 | add-ons/kernel/bus_managers/scsi | all AHCI, virtio-scsi and USB disk I/O | 23 | 516 | 122 KB | 4.22 |
| 12 | servers/registrar | app launch, roster, MIME, shutdown | 50 | 1974 | 354 KB | 5.56 |
| 13 | kits/app | BApplication, BLooper, BMessage | 86 | 2332 | 404 KB | 5.77 |
| 14 | system/kernel/scheduler | every thread switch | 46 | 986 | 143 KB | 6.85 |
| 15 | system/kernel/slab | kernel object allocator | 53 | 1108 | 143 KB | 7.72 |

Next quietest: kernel device_manager, network stack core, UDP, AHCI and ATA bus drivers (7-9.5 L/KB).
Suggested angles:
- Disk I/O path (ata -> scsi bus manager -> disk_device_manager): every disk access, the SCSI layer
  already gave panics (nvmm-audit's SCSI fixes).
- Boot path (packagefs, hpkg reader, boot loader readers): parses on-disk data; fits the fuzzing list
  above.
- scheduler and slab: performance/scaling audit candidates. (2026-12-25: the scheduler correctness audit,
  CPU and I/O scheduler, is claimed by nvmm-audit, hf sched-audit; slab is still open.)
- kits/app and registrar: hangs and shutdown problems (#1362, #1433 were registrar hangs).
Caveat: few changes may mean stable, not neglected. kernel/cache (12.8) left out, it is being worked on.

## intel_pstates: HWP limits in globals that all CPUs write at once (found 2026-12-25, reading only)
set_normal_pstate() (src/add-ons/kernel/power/cpufreq/intel_pstates/intel_pstates.cpp:390-402) runs on all CPUs at once
and stores the capabilities it reads in sHWPLowest/sHWPHighest before building its request from them. On a CPU with
fast and slow cores, a core can ask for another core's maximum until the next mode change. Fix: make them locals, as
#1982 does for amd_pstates. Needs a hybrid Intel CPU to see an effect. Check #1982 and upstream first.

## h2generic: adapters unplugged before their first open are never freed (found 2026-12-26 with #2212)
device_removed() only marks the adapter as disconnected; kill_device() runs in device_free(), so an adapter that nobody
opened keeps its memory and its slot. The table has 16 slots (MAX_BT_GENERIC_USB_DEVICES): after 16 such unplugs no new
adapter should be accepted until the driver is unloaded. Seen in the test logs as "still present?" at unload; the full table was not tried.
A fix must not race with an adapter that is open or being opened. Check #1775, #1938, #1981 and upstream first.

## ext2: truncating can fail, and some volumes no longer mount (found 2026-12-26 with #2169, reading only)
On main 0d8af98018, src/add-ons/kernel/file_systems/ext2:
- _ShrinkDataStream() returns the result of Shrink() since a5d5642a6c. DataStream::Shrink() with exactly 12 blocks before and
  after skips the direct part and still goes to _RemoveFromIndirectBlock(), which marks the unused indirect pointer (block 0)
  for freeing. BlockAllocator::Free() refuses block 0, so ftruncate() of a 48 KiB file to 47 KiB (4 KiB blocks, no extents)
  should fail with B_BAD_DATA. Files with holes should hit the same check.
- Volume::Mount() refuses a volume whose last block is cut off by the end of the partition since bf49a7c854. The one-block
  tolerance had been added on purpose in 732f5f0f87.
Reproduce first, then check open PRs by janos-szenfner and upstream.
- ext4: volumes with more than 2^32 blocks (16 TB with 4 KB blocks): `blockGroup * BlocksPerGroup()` in BlockAllocator.cpp:130 is a 32-bit multiplication, so allocations return wrong block numbers. Found by reading 2026-12-27 (bfs-reset), not tested.

## BFS: formatting leaves a journal and its thread behind (found 2026-12-30, bfs-reset, nobody works on it)
Volume::Initialize() creates the journal, but nothing deletes it: ~Volume() does not, and bfs_initialize() just returns. Each format leaves the Journal object, its semaphore and a sleeping "bfs log flusher" thread (still in main 710fed69985, by reading). SEEN in kernel debugger thread lists on VMs 108 and 109: one more such thread per formatted disk (7 after 7 rounds), none of them belonging to a mounted volume. The thread keeps a pointer to the journal, whose volume is gone; it only sleeps, so no crash is known. Fix idea: shut the journal down and delete it in Initialize() on success and on every error path. Related, but different: #2057 (failed mounts), #2425 (order at unmount). Other systems not checked.
