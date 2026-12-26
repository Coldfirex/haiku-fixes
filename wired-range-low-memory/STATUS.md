# Disk I/O to kernel memory fails when memory is low (branch wired-range-low-memory, untested)

## 0 failed reads on VM 108 (2026-12-26)
Two 40-round low memory runs without this change (see bfs-put-vnode-journal-wait) had no failed disk I/O, so an A/B with that load would
prove nothing. The A/B (wrl-108.sh) is on hold until a load makes reads fail. Seen so far only on the laptop (NVMe).
