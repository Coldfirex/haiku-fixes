Draft. Still to do: test results (x86_64, x86_gcc2h), last review.

## What

`block_cache_prefetch()` loses a small amount of kernel memory each time the I/O request for the read can't be set up.

## Why

A `BlockPrefetcher` deletes itself when its request has finished. If `IORequest::Init()` fails in `ReadAsync()`, there is no request that could finish, and `block_cache_prefetch()` doesn't delete the object after calling `ReadAsync()`. The object and its two arrays are lost: 24 bytes per block on 64-bit, plus the object itself.

Now `ReadAsync()` deletes it on this path, too. `Init()` only fails when there is no memory for the request, so this is rare. FAT is the only file system that prefetches.

12akakor noted this in the review of #2287. Haiku has the same code. air/OS deletes the object in `block_cache_prefetch()` instead.

## Revert plan

Revert the commit. It is one line and a comment, and nothing depends on it.

## How this was tested

The tests are still running, on x86_64 and x86_gcc2h: test kernels where every third request fails to set up and the live prefetchers are counted, without and with this change. The results will be added here.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
