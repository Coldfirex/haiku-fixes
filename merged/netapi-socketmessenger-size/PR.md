Title: libnetapi: bound the size of BSocketMessenger messages
Branch: netapi-socketmessenger-size

**Stacked on #1205**, which rewrites the same read code; until that merges this PR also shows its three commits. Only the last commit is new here.

BSocketMessenger allocated whatever message size the peer put in the message header. A peer could make it allocate as much memory as the system would give it, and then never send the data. Messages larger than 64 MiB are now refused: reading one fails like a malformed header does, and sending one fails with `B_BUFFER_OVERFLOW` before anything is written, so both ends agree on the limit.

The wire format is unchanged. It sends the size as an `ssize_t`, so 32-bit and 64-bit peers cannot talk to each other; changing that would break existing peers, so this PR leaves it alone.

Haiku master has the same unbounded allocation.

## Revert plan

Revert 65828ad68d. Nothing depends on it.

## How this was tested

A test program (`nl2.cpp`, in the hf record) against two builds of libbnetapi.so, made the same way from #1205's branch without and with this commit, and chosen with LIBRARY_PATH; nothing was installed. It ran under the guarded heap (`MALLOC_DEBUG=g`). A local peer announced a 1 GiB message and sent nothing more; the team's area sizes were summed 1.5 s later. Another peer counted the bytes it received.

| Case | #1205 | this change |
|---|---|---|
| Peer announces 1 GiB | areas +1024 MiB | areas +0 MiB |
| Send with 8 MiB of data | sent, all bytes received | sent, all bytes received |
| Send with 65 MiB of data | sent, all bytes received | `B_BUFFER_OVERFLOW`, 0 bytes sent |

The results are the same on x86_64 (gcc 15) and on x86_gcc2, with both gcc 2.95.3 and the x86 secondary architecture (gcc 15). Exported symbols are unchanged. Re-run on top of the updated #1205 (socket lock added there): same results on all three builds.

## Known limits

- 64 MiB is a fixed limit. The class has no way to change it without new API.
- The size field is still an `ssize_t`, so 32-bit and 64-bit peers stay incompatible (see above).

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
