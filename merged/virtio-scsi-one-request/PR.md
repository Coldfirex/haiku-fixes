<!-- POSTED 2026-12-22 as #1817, branch virtio-scsi-one-request 0c26036d05. -->
virtio_scsi: take one request at a time

With two disks on one virtio-scsi controller (two LUNs, or two targets), all I/O to both disks can stop for good under load. The machine stays up and answers on the network, but every process using either disk waits forever.

Why: `PathInquiry()` tells the SCSI bus manager that the controller takes `cmd_per_lun` requests at once (128 on QEMU), but `ExecuteRequest()` has a single `VirtioSCSIRequest` and waits for it to finish. A request for the second disk then arrives while one runs; `VirtioSCSIRequest::Start()` turns it away as busy, and `scsi_io()` requeues it with a bus overflow. The overflow is cleared only when a running request finishes. If the running request finished between the busy answer and the requeue, nothing is left to clear it, and the bus manager sends nothing more to either disk.

The change reports a queue of one request, which is what the driver can actually do. The bus manager then sends the next request when the last one has finished, and never gets a busy answer.

## Found by / Standard / Other systems

- Found by a stress test that puts a BFS volume on each of two disks on one virtio-scsi controller (LUN 0 and 1) and runs `stress-ng --filerace 2 --hdd 1` plus a copy-and-compare loop on both at once. The disk on LUN 1 is only found since #1613.
- Linux (`drivers/scsi/virtio_scsi.c`) and FreeBSD (`vtscsi`) allocate a request per queue slot, so they can advertise the virtqueue size. Haiku has the same `hba_queue_size` line and the same single request as RenkuOS.
- The race in the bus manager itself (a bus overflow set after the last running request finished is never cleared) is left alone here; it is generic code, and the other SIM that answers busy, Hyper-V, advertises exactly as many slots as it has requests (2), so the bus manager never sends it one too many. A follow-up could make `scsi_requeue_request()` check for that, or give `virtio_scsi` several requests, which would also let it use the virtqueue.

## Revert plan

Revert the commit; nothing depends on it and nothing on disk changes. Two disks on one virtio-scsi controller can then hang again under load.

## How this was tested

The device is QEMU's virtio-scsi controller (`virtio-scsi-pci`, PCI 1af4:1004), QEMU 11.1.3 on Proxmox VE 9.3; there is no physical virtio-scsi hardware. Two temporary disks were attached as LUN 0 and 1 of that controller for each run. The md5 of the loaded driver, kernel and file system was checked after each restart; serial log kept for every run.

| | stock driver | with this commit |
|---|---|---|
| x86_64 VM, kernel and BFS from main 4e920a21cf + #1511 + #1613 + #1657, the load above, 3 runs | hung 3 of 3 (every SCSI scheduler and page writer thread waiting, no panic) | 0 of 3 hung; stress-ng failed 0, 64-82 copies per volume, 0 bad; full `checkfs` clean on both volumes after each run |
| the same, but one controller per disk, 3 runs | 0 of 3 hung | |
| x86 gcc2 VM, built on the VM: kernel, BFS and SCSI bus manager from main d189dfbbeb + #1613, the same load | hung 2 of 2 runs (load still running 15 min after a 5-minute run; ssh fine, no panic) | 2 of 2 load rounds passed; stress-ng failed 0, 253 copies, 0 bad (each round stopped early when a volume was full) |
| x86 gcc2 VM, speed, the same kernel build for both drivers, 6 rounds alternating, 5 reps each, host load logged | raw read 1 GiB 760-946 MB/s, raw write 512 MiB 154-321 MB/s, both disks read at once 386-468 MB/s each (rounds with host load below 5) | 764-901 MB/s, 289-326 MB/s, 427-479 MB/s each |

The speed numbers follow the host's load, not the driver: in the two rounds with a busy host (load 7 and 11) both drivers were slower. No difference is expected: the stock driver also runs one request at a time; this commit only stops the bus manager from offering more.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
