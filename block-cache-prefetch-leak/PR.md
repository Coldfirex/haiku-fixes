## What

`block_cache_prefetch()` loses a small amount of kernel memory each time the I/O request for the read can't be set up.

## Why

A `BlockPrefetcher` deletes itself when its request has finished. If `IORequest::Init()` fails in `ReadAsync()`, there is no request that could finish, and `block_cache_prefetch()` doesn't delete the object after calling `ReadAsync()`. The object and its two arrays are lost: 24 bytes per block on 64-bit, plus the object itself.

Now `ReadAsync()` deletes it on this path, too. `Init()` only fails when there is no memory for the request, so this is rare. FAT is the only file system that prefetches.

12akakor noted this in the review of #2287. Haiku has the same code. air/OS deletes the object in `block_cache_prefetch()` instead.

## Revert plan

Revert the commit. It is one line and a comment, and nothing depends on it.

## How this was tested

Test kernels where every third request of a prefetch fails to set up and the live prefetchers are counted, without and with this change. The test uses a FAT volume of 500 MB with 1204 files. It is mounted 200 times and read each time, then mounted and read again for three rounds with only 0 to 4 MB of free memory.

| | x86_64, without | x86_64, with | x86_gcc2h, without | x86_gcc2h, with |
|---|---|---|---|---|
| Failed requests after 200 mounts | 2933 of 8800 | 2933 of 8800 | 2933 of 8800 | 2933 of 8800 |
| Live prefetchers | 2934 | 1 | 2934 | 1 |
| Memory they use | 1643760 bytes | 432 bytes | 1334592 bytes | 348 bytes |
| Mounts with low memory | 5 | 4 | 66 | 74 |
| Live prefetchers at the end | 2984 | 1 | 3867 | 1 |
| Files read back wrong | 0 | 0 | 0 | 0 |
| Kernel panics | 0 | 0 | 0 | 0 |

The one that is left is the prefetcher that is just being counted. The test kernels are hrev60072 (main at bec45c8f90) with #2287.

**Real hardware:** Dell XPS 15 9560 (8 CPUs, 32 GB, NVMe, x86_64), the same test with this change only ([output](https://github.com/Coldfirex/haiku-fixes/blob/main/block-cache-prefetch-leak/evidence/x86_64-laptop-with-fix.txt)). 1 live prefetcher (432 bytes) was left after 200 mounts with 2933 of 8800 requests failed, and still 1 after 389 more mounts with 1 to 3 MB of free memory. No file was read back wrong and nothing panicked. `checkfs` found no errors on the boot volume.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
