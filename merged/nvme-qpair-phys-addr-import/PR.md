Title: Upstream Haiku import: nvme (f1a3959524)

Target: RenkuOS/Source `main`. One imported commit and one ledger commit.

Imports one nvme commit from Haiku with `git cherry-pick -x`, original
author kept, plus our `Signed-off-by`:

- `f1a3959524` nvme: use phys_addr_t in nvme_qpair_construct().
  On 32-bit x86, `nvme_qpair_construct()` passes the address of an
  `unsigned long` (4 bytes) to `nvme_mem_alloc_node()`, which stores a
  `phys_addr_t` (8 bytes, because of PAE) there. That writes 4 bytes past
  the local variable on the stack and cuts the upper half off the DMA
  addresses taken from it. gcc 15 rejects the pointer types, even with
  `-Wno-error`, so `nvme_disk` from `main` does not build for 32-bit with
  it. On x86_64 both types are 64 bits wide and nothing changes.

The commit applied without conflicts. The ledger row is in `UPSTREAM.md`.
RenkuOS `main` still has the old code; air/OS and R5OS already carry this
fix.

## Revert plan

Revert the two commits (`e6363490a5` first, then `609b009703`); nothing else
depends on them. After a revert, `nvme_disk` again fails to build for
32-bit x86 with gcc 15, and the x86_64 driver stays the same.

## How this was tested

Built from `main` 76688df9fd with the import.

- x86_64 (gcc 15.3.0): `nvme_disk` is byte-identical with and without the
  import (md5 589bf5d9, the same 12 warnings in libnvme both times, none
  new). x86_64 hardware therefore sees no change. The same binary ran
  today's x86_64 NVMe tests on the VM.
- 32-bit x86 (`x86_gcc2h` image, gcc 15.3.0): builds; without the import
  the build stops in `nvme_qpair.c`.
- 32-bit runtime, Proxmox/QEMU emulated NVMe controller (256 MiB drive,
  `-device nvme`), with this driver, in four runs on two VMs: the driver
  attached, BFS was created on the drive, files were written, the volume
  was remounted and the data compared intact. With I/O errors injected
  through QEMU blkdebug, the driver reported every failed command
  ("read at LBA 0 of 8 blocks failed!", "write at LBA 8228 ...") and the
  next boot found the volume consistent (`checkfs`: 0 blocks not
  allocated, 0 already set).

## Known limits

No 32-bit machine with a real NVMe drive was available. The only NVMe
hardware here is a Dell XPS 15 9560 laptop (SK hynix PC300, PCI
`1c5c:1285`), which runs x86_64, where the driver binary is unchanged.
The 32-bit results come from QEMU's NVMe emulation, which does not show
controller quirks or real DMA above 4 GiB.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
