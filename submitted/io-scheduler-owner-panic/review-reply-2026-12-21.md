Howdy! Thanks for the careful read. Both points are done.

**1. 4 KiB random I/O, before and after.** The setup:
- **VM and disk:** x86_64 VM (Proxmox, nightly hrev60072+3365 underneath), raw `/dev/disk/scsi/0/0/0/raw` on an AHCI controller, backed by an SSD on the host.
- **Kernels:** A is this PR's base (main 1c67d1c1fa) and B is A plus this PR, built from the same tree. The md5 of the loaded kernel was checked after each boot.
- **Tool:** a small test program, `rio4k`, doing aligned 4 KiB `pread()`/`pwrite()` at random offsets within 2 GiB, from 1 or 8 threads with one request in flight each, 20 s per run.
- **Order:** one warm-up boot was discarded, then the kernels booted alternately, A B A B A B, with 3 runs per pattern per boot. The host is shared with other VMs, so its load was logged next to every run. The table uses the runs at host load below 3.5 (5 to 9 per row), as medians.

| pattern | IOPS A → B | p50 µs A → B | p99 µs A → B |
|---|---|---|---|
| read, 1 thread | 3873 → 3953 (+2 %) | 238 → 233 | 741 → 717 |
| read, 8 threads | 4537 → 4719 (+4 %) | 1630 → 1658 | 2811 → 3319 (+18 %) |
| write, 1 thread | 6040 → 6450 (+7 %) | 146 → 141 | 559 → 557 |
| write, 8 threads | 8089 → 8522 (+5 %) | 909 → 905 | 1982 → 2064 (+4 %) |
| 70/30 mix, 8 threads | 4979 → 4849 (-3 %) | 1432 → 1511 | 3867 → 4339 (+12 %) |

- **Throughput and median latency:** the same within the noise; the per-run ranges overlap in every row.
- **Tail latency:** the one real cost is the p99 with 8 parallel threads, about +0.5 ms for 8 readers and +0.5 ms for the mix. Every B run of 8 readers was above every low-load A run, so I read it as an effect, not noise. It is what shorter owner turns should cost: the 8 owners are served in more, smaller slices.
- **Health:** no errors, no panics.
- **Not covered:** I don't have a virtio_block disk on that VM, and the noise of a shared host is several percent, so differences below that aren't resolved.

**2. Trailers.** The three ported commits no longer carry `Co-Authored-By: Claude …`; the first one now says `Assisted-by: Claude Fable 5.2` as well as `Assisted-by: Claude Opus 5.5`. Only the messages changed: same trees, authors and dates (new head 5f2e8c669f, the base is still 1c67d1c1fa).

**The remaining panic** ("no requests for any of the N active owners"): I'd like to keep it. It only fires when an owner sits in the active list with no requests at all, which is a bookkeeping bug in the owner lists rather than a device that is slow or stuck. `_NoProgress()` covers the latter, and there the log and the pause are the right answer. For the bookkeeping case the panic names the owner and its thread, which the stall log would not. If you still prefer a log line there, I'll change it.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
