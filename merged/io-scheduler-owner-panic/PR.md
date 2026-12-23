kernel/device_manager: I/O scheduler owner turns, and no panic when an owner has nothing to start (Haiku #14869)

`IOSchedulerSimple::_Scheduler()` panics with

```
PANIC: no more requests for owner 0x... (thread N)
```

when the owner its iteration starts with has no request left and its waiting operations cannot start. Those are operations that write part of a block: they read the block in a first phase, wait in the owner's list for the second, and set write blocks that hold back other writes to the same block. The panic is a debugging check (Haiku #14869, open since 2019), not a state the scheduler cannot handle, and with a 32-bit VM and an AHCI disk a write, fsync and truncate test hit it in 2 of 6 ten-minute runs.

Removing the check alone is not enough. On a device with a single DMA buffer (usb_disk) the next iteration then starts with the same owner again, finds nothing again, and the scheduler thread spins: every request to that disk waits, and so does `sync()` at shutdown. That happened on real hardware with a minimal version of this fix, and on a VM with an emulated USB disk.

air/OS (a Haiku fork, MIT like this code) had already fixed both, in three commits ported here unchanged, with their authorship:

1. **An owner's turn ends with its quantum** (airos-works/haiku#152). An iteration that stops in the middle of an owner's quantum now goes on with that owner and what is left of the quantum, rather than giving it a new quantum every time. An owner with nothing to add passes the turn to the next one instead of ending the iteration (the panic goes); every operation costs at least a minimum share of the quantum, so an owner of many small operations does not keep a slow device for hundreds of commands per turn. The only panic left is for a whole round of the owners in which none had anything at all.
2. **Run the operations that wait for their next phase when nothing else can start** (airos-works/haiku#269). If every operation or DMA buffer is held by an operation parked in an owner's list, those are started directly; they need nothing new. If still nothing can start, the scheduler logs its state (owners, operations, buffers, write blocks) and sleeps 10 ms instead of spinning, with a report every 10 s while that lasts.
3. **The stall report's operation total without a DMA resource.**

And one commit of mine:

4. **Keep the size of `IOSchedulerSimple`.** Drivers (usb_disk, scsi_disk, scsi_cd, mmc_disk, the sdhci busses and others) allocate the scheduler with `new`, so its size is built into them. The first commit added a field; with a kernel newer than the drivers the constructor wrote past their allocation. The value is now computed where it is used; the class keeps its size and only gains private non-virtual methods.

## Found by / Standard / Other systems

- **Found by:** the write, fsync and truncate test below on a 32-bit VM, while testing #1758 (the panic happened with and without it).
- **Standard:** none; this is scheduling policy inside the kernel.
- **Other systems:** Haiku has the same code and the panic (#14869). air/OS: fixed by the three commits ported here. R5OS: its distro kernel has the first of them; its `haiku/` copy still has the panic. Linux's blk-mq does not need this: a request that cannot get a tag or a driver resource is put back on the dispatch list and the queue is re-run when one is freed, and nothing in the dispatch path panics on an empty owner.

## Revert plan

Revert the four commits together (or the last three alone, which brings back only the spin on single-buffer devices and the field). Nothing on disk changes and no interface outside the device manager changes. Reverting all four brings back the panic (Haiku #14869).

## How this was tested

The test: 4 files at once, each with a thread writing 64 KiB blocks with `pwrite()` + `fsync()`, one doing `msync()` on a mapping and one truncating and growing the file again, on a fresh BFS volume, 10 minutes per run; `checkfs` after each run; a serial log on the host; loaded md5s checked after each restart. Kernels built from main fbc6824e22 (and 76688df9fd + #1758 for 32-bit), BFS from the same tree.

| | without the change | with the change |
|---|---|---|
| x86 gcc2 VM (AHCI disk, 3092), 6 runs | main + #1758: 2 of 6 runs panicked with "no more requests for owner" | 6 of 6 runs: no panic, `checkfs` 0 after each |
| x86_64 VM with an emulated USB disk (QEMU xHCI + usb-storage), the test, `stress-ng --iomix 2`, `stress-ng --hdd 2 --hdd-opts fsync`, then the test twice more | a minimal fix (only the panic removed, turn passed on): the scheduler thread spun from the first minute, the test never finished | all 5 runs finished, `checkfs` 0 after each, the scheduler thread idle afterwards, no panic in the serial log |
| Laptop (x86_64), USB disk: the test, then `stress-ng --hdd 2 --hdd-opts fsync`, 10 min each | the minimal fix: the same spin; shutdown hung in `sync()` | both finished, `checkfs` 0 after each, the scheduler thread idle afterwards, normal shutdown |

Machines: Proxmox VMs (QEMU, q35) on hrev60072+3365 (x86_64) and hrev60072+3092 (x86 gcc2), each with the test kernel; a Dell XPS 15 9560 laptop with a Seagate Backup Plus Slim 2 TB USB disk, on hrev60072+3365 with the test kernel. The truncate test logs "Failed to write page" lines with and without this change (short writes against the truncation, fixed by #1757). iomix on x86_64: stopped by the OOM killer after 7 min in every run (page-table leak fixed separately in #1756).

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
