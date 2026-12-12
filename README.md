# Haiku networking notes

One folder per issue. The patch and its test (if any) live together.
These are notes and reproducers, not a Haiku Gerrit submission.
Do not send the generated patches to review.haiku-os.org as-is.

**How to pull, baseline on packaged modules, apply, overlay, retest,
and upload to Gerrit:** [`GUEST-WORKFLOW.md`](GUEST-WORKFLOW.md).
Stock numbers are taken *before* any file is copied into
`~/config/non-packaged`. Do not use an issue folder as the howto.

Patches follow the Haiku coding guidelines:
https://www.haiku-os.org/development/coding-guidelines/

Status folders: [`submitted/`](submitted/README.md) (open PR, not merged),
[`merged/`](merged/README.md), `hold/`, `abandoned/`. Not submitted: repo root (list below).

Not submitted (repo root). Nothing in this list is on Gerrit:

```
power-preferences/       battery power saving checkboxes
power-daemon-scheduler/  apply scheduler mode from the AC adapter (on brightness-keys)
acpi-video-brightness/   acpi_video driver: _BCL 0x86/0x87 notifications
abandoned/touchpad-drag-wide-contact/ width check was not the cause
syslog-remote-forward/   optional RFC 3164 UDP client in syslog_daemon
wireless-autojoin-poll/  poll for scan results when WLAN_SCANNED is missing
netapi-resolver-cache-lru/ resolver cache LRU one-liner (libnetapi audit item 4); pushed, PR to open
```

MediaConverter: fixes submitted as PRs #1145-#1151 (in submitted/); audit and test tools: [`mediaconverter-audit/STATUS`](mediaconverter-audit/STATUS).
Media Kit: audio encoding fix merged as PR #1153 (merged/ffmpeg-audio-frame-format); remaining audio issues in TODO.md.
Media Kit: planar sample formats (AC-3/AAC) merged as PR #1154, depends on #1153 (merged/ffmpeg-audio-planar).
Media Kit: codec header data for the writer (Haiku Trac #18233) merged as PR #1156, depends on #1154
(merged/ffmpeg-codec-header).
Media Kit: encoder drain at the end of a track merged as PR #1157 (merged/ffmpeg-encoder-drain).
Media Kit: chunk cache end-of-stream fix PR #1158 and decoder drain (FLAC last frame) PR #1159, depends on #1158
(merged/media-chunkcache-end, submitted/ffmpeg-decoder-drain; both from main).
Media Kit: audio frame size for the writer (AVI + FLAC 2 MB -> 31 KB) merged as PR #1160 (merged/ffmpeg-audio-frame-size).

BFS (submission order and rules: [`bfs-submission-plan.md`](bfs-submission-plan.md); tests: [`unit-test-plan.md`](unit-test-plan.md)):

```
bfs-fsync-durable/          fsync() makes data durable; crash + boot-disk tested, waits for PR 981
bfs-journal-ioerror/        journal write errors; x86_64 fault injection only, on bfs-fsync-durable
bfs-journal-replay-races/   flush before writing the log end, entry-list race; split out of the fsync series, on main
bfs-log-flush-before-start/ flush the drive cache before moving the log start; split out of the fsync series, on main
bfs-journal-stalls-15585/   #15585 stalls: cause, measurements, local fixes; paused 2026-12-05
upstream-notes/             questions for upstream before any patch (VFS unlink, NVMe flush hang)
```

Reviewed against RenkuOS/Source main on 2026-11-27. These were regenerated so they apply cleanly:

- tcp-spawn-abort
- virtio-net-addmulti-user-memcpy (since merged, RenkuOS PR 717)
- arp-queued-send
- syslog-message-truncation

The rest of the active list still matches current RenkuOS with only trivial offsets.

Re-reviewed against RenkuOS/Source 998d8d3 on 2026-11-30 and regenerated
with `git format-patch` (git am clean, Signed-off-by + Assisted-by):

- syslog-message-truncation (dead else branch removed)
- tcp-spawn-abort (commit message: SYN-ACK failure is not touched)
- arp-queued-send (unreachable NULL-protocol guard dropped)
- network-prefs-gateway-fallback (Apply hunk dropped; it blocked
  clearing the gateway)
- net-server-reapply-gateway (no code change, no offsets)
- webpositive-clear-downloads-on-exit (shorter message constant)

Second pass the same day, every other root patch (gcc 15 fixes left
alone). All regenerated with `git format-patch -k` and checked with
`git am` on 998d8d3; see each STATUS for what changed:

- arp-protocol-teardown, arp-reject-learn (split: arp-reply-header),
  udp-unicast-enqueue (use-after-free fixed), udp-loopback-checksum,
  ipv4-multicast-refs (group holds a reference), ipv4-fragment-reassemble
  (double free, stale packet), xhci-physical-fragment (TD Fragment rule),
  i2c-hid-extended-irq (level IRQ masked), touchpad-multifinger-liftoff,
  intel-extreme-extra-modes (internal panel only), wireless-autojoin-poll
  (non-blocking), acpi-battery-source-log, pch-i2c-bus-recovery,
  usb-disk-* (raw-command uses <bus/SCSI.h>), power-daemon-scheduler and
  power-preferences (user settings file, lid), syslog-remote-forward (integration patch),
  acpi-video-brightness (in-tree driver) + power-daemon-brightness-keys.
- wifi-ssid-group and wireless-autojoin-retry moved to abandoned/
  (superseded by RenkuOS).

Do-not-submit locals live under [`hold/`](hold/README.md):

```
hold/virtio-block-get-driver/
hold/virtio-scsi-register-get-driver/
hold/virtio-scsi-controller-get-driver/
hold/virtio-net-interrupt-uninit/
hold/virtio-rx-freelist/
hold/net-server-interface-network/  interfaces network name read from parent
hold/processcontroller-scheduler-settings/ only with the power_daemon policy
hold/acpi-battery-source-log/ on-battery log; rate-0 reading logs the wrong source
hold/webpositive-self-signed-cert/ no self-signed cert prompt; fix belongs in HaikuWebKit
hold/mediaconverter-default-codecs/ waits for working audio encoding (TODO.md)
hold/mediaconverter-buffers/  defensive only; buffer sizes never changed in tests
```

Known issues found while testing, no patch yet: [`TODO.md`](TODO.md).

Merged upstream lives under [`merged/`](merged/README.md).
Abandoned changes live under [`abandoned/`](abandoned/README.md):

```
abandoned/virtio-block-blksize-zero/  Gerrit 11833 (spec has no blk_size==0 fallback)
abandoned/udp-receiveerror/           never submitted; consumer already frees on error
abandoned/udp-loopback-checksum/      never submitted; makes loopback UDP worse (sender floods receiver)
abandoned/ipv4-error-received/        never submitted; consumer already frees on error
abandoned/ipv6-error-received/        never submitted; consumer already frees on error
abandoned/mediaplayer-stop-uninit/    #18714 fixed by Gerrit 11966 (nipos)
abandoned/i2c-hid-no-ready-poll/      temporary snooze; real fix is i2c-hid-extended-irq
abandoned/mouse-usb-device-not-ready/ B_DEV_NOT_READY means removed; retry would leak
```

```
merged/virtio-gpu-detach-backing/   Gerrit 11771 / 0438319c
merged/virtio-gpu-mutex-uninit/     Gerrit 11776 / 768d4e6c
merged/virtio-gpu-clone-fd/         Gerrit 11783 / 55d56e03
merged/virtio-free-id/              Gerrit 11784 / bf90d383
merged/arp-request-buffer-dtor/     Gerrit 11789 / 6c10ad5b
merged/ipv4-multicast-filtermode/   Gerrit 11791 / 8d435047
merged/udp-deliverdata/             Gerrit 11792 / 1ca7d0a6
merged/virtio-tx-freelist/          Gerrit 11807 / d42d1ebd
merged/virtio-gpu-free-areas/       Gerrit 11824
merged/ipv4-multicast-if/           Gerrit 11827 / 04c75f4b
merged/virtio-block-uninit-dma/     Gerrit 11843 / 40f89b3f
merged/tcp-error-received/          Gerrit 11847 / 6c12327e
merged/ipv4-multicast-filter/       Gerrit 11850 / e6ecc742
merged/virtio-gpu-open-shared-area/ Gerrit 11851 / 83d859ac
merged/virtio-net-mutex-uninit/     Gerrit 11858 / 1832af68
merged/icmp-error-reply/            Gerrit 11869 / a4aa8679
merged/aboutsystem-copyright-years/ Gerrit 12024 / ee7ac6ab
merged/bluetooth-sdp-typos/         Gerrit 12064 / 50014019
merged/time-error-typos/            Gerrit 12066 / b99074d5
merged/icon-o-matic-typos/          Gerrit 12068 / e7e87385
merged/mail-utils-typos/            Gerrit 12067 / f0b22698
merged/ac-adapter-log/              Gerrit 12047
```

Gerrit tracking lives in each folder as `STATUS`.
Do not send the GitHub `.patch` files to review.haiku-os.org as-is.
Do not submit `hold/` or re-push `abandoned/` / `merged/`.

See also https://github.com/Coldfirex/haiku-fixes/issues/1 (Network prefs
gateway blank after ifconfig down; not ARP).

Shared rules:

- Guest trees: `/boot/home/Desktop/sources/{haiku,haiku-fixes}`
- Always `export HAIKU_SRC` (helpers do not search Desktop)
- `chmod +x work.sh gerrit.sh on-haiku.sh`
- Do **not** use `on-haiku.sh go` for this series
- Full order (packaged baseline first): `GUEST-WORKFLOW.md`
- New commit + new Change-Id per issue; do not amend merged Change-Ids
- Do not re-push abandoned/, merged/, or hold/
