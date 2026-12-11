Title: libnetapi: fix BAbstractSocket's copy constructor
Branch: netapi-abstractsocket-copy

Two bugs in the copy constructor that BSocket and BDatagramSocket use:

- **`fIsBound` was not copied.** The copy's `IsBound()` returned whatever was in the memory before, and `Listen()` on a copy of a bound socket failed or worked depending on it.
- **An unopened socket was dup()ed.** Copying a socket that was never opened called `dup(-1)`, which turned the copy's init status from "not initialised" into `EBADF`. The copy now keeps the original's status. If `dup()` fails, the copy is marked unbound and unconnected as well.

Haiku master has the same code.

## Revert plan

Revert a240673. Nothing depends on it.

## How this was tested

A test program (`nl2.cpp`, in the hf record) against libbnetapi.so built from main and from this branch, the same way for both, chosen with LIBRARY_PATH; nothing was installed. It ran under the guarded heap (`MALLOC_DEBUG=g`). Copies were constructed with placement new over memory filled first with 0x00, then 0xff, so a member the constructor leaves alone shows up.

| Case | main | this change |
|---|---|---|
| Copy of a never-opened BSocket | InitCheck `EBADF` (the original says `B_NO_INIT`) | InitCheck `B_NO_INIT` |
| Copy of a bound socket, memory 0x00 | IsBound 0, Listen `B_NO_INIT` | IsBound 1, Listen `B_OK` |
| Copy of a bound socket, memory 0xff | IsBound 255, Listen `B_OK` | IsBound 1, Listen `B_OK` |

The results are the same on x86_64 (gcc 15) and on x86_gcc2, with both gcc 2.95.3 and the x86 secondary architecture (gcc 15). Exported symbols are unchanged.

## Known limits

- None known.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
