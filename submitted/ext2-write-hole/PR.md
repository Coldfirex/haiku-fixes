Writing into a hole of a file on an ext2, ext3 or ext4 volume panicked the kernel. Such a write is refused now with `B_NOT_SUPPORTED`.

Needs #2338, #2339 and #2340 first.

## What is wrong

The driver never allocates blocks for the existing part of a file. If there is a hole, which Linux makes for example, the data went into the file cache. When the page was written back, the kernel panicked with "sparse write attempt".

## What changes

- `write()` into a hole returns an error, and so does growing a file with `ftruncate()` if its last block is in a hole. The blocks around the hole can be written.
- Pages that were changed through a mapping cannot be refused this way. These changes are dropped with a message in the syslog, and the next `fsync()` of the file returns an error. If the file system returned an error for the page itself, it would stay modified, be tried forever, and could finally block the writes to other files on the device.
- Swap, and volumes in a mounted image file, get the error directly.
- If the device writes less than asked for, an error is returned.

Allocating blocks for holes would be better, but is a much larger change.

## Limits

- On volumes with 1 KB or 2 KB blocks, a write next to a hole is refused, too, if both are in the same 4 KB page. Changes through a mapping in such a page can be reported as lost though they were saved.
- `msync()` does not return the error. If the file was closed and is not in memory anymore, a later `fsync()` does not, either.

Each write to an existing part of a file looks up its range in the file map first. The speed of this was not measured.

## Revert plan

Revert the commit. Nothing on the disk depends on it.

## How this was tested

Change class: file system. Tested in VMs only so far, on file system images; there was no run on real hardware and no long stress run.

The tested build had this change and 15 other ext2 fixes in it, on `main` (7be645aa65). This change was not tested alone. The checksums of the loaded files were compared with the build before each run. No test made a device write less than asked for; that part was only checked by reading.

| | hrev60072+4281, x86_64 | Fixed, x86_64 | Fixed, x86_gcc2h |
|---|---|---|---|
| `write()` into a hole | panic | refused | refused |
| Change a hole and the block after it through a mapping | panic | block saved, `fsync()` returns an error once | block saved, `fsync()` returns an error once |
| Grow a file that ends in a hole | not run | refused, size unchanged | refused, size unchanged |
| `O_NOCACHE` write into a hole | not run | refused | refused |
| Write a file on a volume in a mounted image file with holes | panic | the changes in holes are not saved; both volumes can be used and unmounted | the changes in holes are not saved; both volumes can be used and unmounted |

🤖 Generated with [Claude Code](https://claude.com/claude-code)

https://claude.ai/code/session_01WbGmTTD39mAaXuRWPWRojm
