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

Submitted, not merged:

```
(none)
```

Not submitted (repo root). Nothing in this list is on Gerrit:

```
power-preferences/       battery power saving checkboxes
power-daemon-scheduler/  apply scheduler mode from the AC adapter (on brightness-keys)
power-daemon-brightness-keys/ brightness keys via acpi_video in power_daemon
acpi-video-brightness/   acpi_video driver: _BCL 0x86/0x87 notifications
tcp-spawn-abort/         listen-queue child leak when _Spawn fails (RenkuOS #783)
abandoned/touchpad-drag-wide-contact/ width check was not the cause
udp-unicast-enqueue/     #18730 enqueue incoming unicast buffer (no clone) (RenkuOS #790)
udp-loopback-checksum/   #18730 skip TX checksum if route is IFF_LOOPBACK
arp-protocol-teardown/   handler leak on init fail; UAF on uninit (RenkuOS #793)
import-haiku-ipv4-multicast/ seven Haiku ipv4 multicast commits (RenkuOS #801)
ipv4-multicast-refs/     group holds its own interface ref; drop the leaks (RenkuOS #802, needs #801)
webpositive-self-signed-cert/ no way to accept a self-signed cert (investigated; HaikuWebKit)
ipv4-fragment-reassemble/ 32-bit fragment end; no leak/double free on merge fail (RenkuOS #784)
network-prefs-gateway-fallback/ #1 keep saved gateway in the IPv4 field (RenkuOS #794)
net-server-reapply-gateway/     #1 restore static default route on IFF_UP (RenkuOS #794)
syslog-remote-forward/   optional RFC 3164 UDP client in syslog_daemon
wireless-autojoin-poll/  poll for scan results when WLAN_SCANNED is missing
virtio-net-ctrl-timeout/      100 ms deadline on control queue commands
i2c-hid-extended-irq/    plain IRQ as input-ready line (RenkuOS #702)
xhci-physical-fragment/  physical bulk TDs past 384 KiB (DVD Babble)
touchpad-multifinger-liftoff/ no pointer jump after a multi-finger gesture
pch-i2c-bus-recovery/    touchpad dead after an I2C read timeout (XPS 15 9560, tested) (RenkuOS #779)
nvme-ctrlr-reset-unused-qpairs/ libnvme reset/fail touched unconstructed qpairs (NULL deref)
nvme-timeout-reset/      30 s command timeout, controller reset, resubmit once (v3; needs #956 + nvme-ctrlr-reset-unused-qpairs)
page-writer-fair-quota/  #15585 slow USB writes stall other disks (modified-page quota) (RenkuOS #960)
nvme-no-apst-quirk/      APST off for SK hynix PC300: drive stops answering (laptop hangs) (RenkuOS #956)
fs-shell-fixes/          bfs_shell: atomic_get_and_set typo; touch and fd 0 (import of upstream 749198b, #20525)
block-cache-test-build/  block_cache_test builds and passes again (test only)
nvme-firmware-revision/  B_GET_DEVICE_FIRMWARE_REVISION; driveinfo shows name/serial/firmware
bfs-log-wrap/            BFS journal: entry filling the log or ending at its end (log_end == log size)
```

Reviewed against RenkuOS/Source main on 2026-11-27. These were regenerated so they apply cleanly:

- tcp-spawn-abort
- virtio-net-addmulti-user-memcpy (since merged, RenkuOS PR 717)
virtio-net-ctrl-timeout/      100 ms deadline on control queue commands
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

`ipv4-multicast-filter/` at the repo root is a leftover pointer. The record is `merged/ipv4-multicast-filter/` (11850).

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
```

Known issues found while testing, no patch yet: [`TODO.md`](TODO.md).

Merged upstream lives under [`merged/`](merged/README.md).
Abandoned changes live under [`abandoned/`](abandoned/README.md):

```
abandoned/virtio-block-blksize-zero/  Gerrit 11833 (spec has no blk_size==0 fallback)
abandoned/udp-receiveerror/           never submitted; consumer already frees on error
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
