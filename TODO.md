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

## MediaPlayer: follow a change of video size (Haiku #20456, user request, 2026-12-13)
When the video size changes (another video track, a cover image, or a stream that changes size
mid-file), reallocate the buffers at the new size and resize the window instead of showing a clipped
or black-padded picture. Read the ticket first (user paste) and check whether Haiku has done it.

## DriveSetup: keyboard leftovers (user request, 2026-12-21)
- The first Down in the disk list selects row 2, not row 1 (BColumnListView, shared library). On a
  machine with the boot disk in row 2 this makes the boot disk the target.
- After Create the list has no selection.
- The RenkuOS-only alert "Set this disk up for booting Haiku?" (MainWindow.cpp) says Haiku.
- No key opens the list's context menu (its items are all in the Partition menu).

## DriveSetup and BFS: say RenkuOS, not Haiku (user request, 2026-12-22)
Default names are already RenkuOS (c9244e4830, d638294fb0: new BFS volumes, the boot layout's partition, image label).
User-visible text still says Haiku: MainWindow.cpp "Set the disk up for booting Haiku instead?" (~1694), "Set this disk up
for booting Haiku?" (~1862), "Could not create the Haiku partition." (~2102), the EFI note (~2175); BFS
InitializeParameterEditor.cpp "Any volume that is intended for booting Haiku must have query" (~157). Check the other
disk_systems add-ons and Installer for the same. Put the strings behind HAIKU_DISTRO_COMPATIBILITY_OFFICIAL like the
Installer does, or just say RenkuOS. (Also listed under DriveSetup keyboard leftovers.)

## pkgman: why is it so slow, and what can be done (user request, 2026-12-22)
Not looked at yet; nothing in TODO, IN-PROGRESS or RenkuOS PRs (only #1175, job titles flushed as they start).
First measure where the time goes for `pkgman refresh`, `pkgman search`, `pkgman install <small pkg>` and
`pkgman full-sync` on VM 108, VM 109 and the laptop: repository download (HTTP, compression, deltas?), cache parse
and libsolv pool load on every command, solver time, package downloads (one at a time? keep-alive?), checksums,
package_daemon activation (packagefs, per-file work), and any fsync or sync. Use the system profiler on a VM (never
kill -9 it) and syslog time stamps. Then compare with Haiku upstream and with apt and pacman (parallel downloads,
cached solver pool, delta repos) and list fixes by gain and risk.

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
