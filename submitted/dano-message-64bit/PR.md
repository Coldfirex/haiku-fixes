Title: MessageAdapter: read the 32 bit sizes of the DANO format on 64 bit
Branch: dano-message-64bit

The DANO message format comes from 32 bit BeOS (Dano, also used by Zeta). Its message size, after the format code, and the total size in a variable size array section are 32 bit values. `_UnflattenDanoMessage()` reads both as `ssize_t`, which is 64 bit on 64 bit systems:

- the message size is read together with the following `what` code as one 64 bit value, and the rest of the header is read four bytes late;
- in a variable size array, the item data is read four bytes late.

So no DANO message can be read on x86_64. 32 bit systems are unaffected, since `ssize_t` is 32 bit there. Found while fuzzing `BMessage::Unflatten()`: of the valid DANO messages the fuzzer wrote, none parsed on x86_64 except some whose `what` code happened to make the size work, while all of them parsed on 32 bit.

This change reads both values as `int32`. On 32 bit nothing changes.

Not changed: in the byte-swapped variant (written on big-endian machines), the sizes and counts inside the sections are still read without swapping; all of them are bounds-checked after reading.

Haiku fixed the variable size array read on 2026-12-03 (08ab2a8f6f, "MessageAdapter: Fixes for 64-bit."), with the same change to those two lines as here, so importing that commit merges cleanly with this one; it is not in main yet. Haiku master still reads the message size as `ssize_t`.

## Revert plan

Revert the commit. Nothing depends on it. DANO messages then cannot be read on 64 bit systems again.

## How this was tested

With a fuzzer for `BMessage::Unflatten()`, which writes random valid messages in each format (DANO as BeOS wrote it, with 32 bit sizes), mutates most of them and leaves one in eight unmutated, using `libbe.so` built from main f3139561f5 through `LIBRARY_PATH` (nothing installed).

**32-bit** (QEMU VM, RenkuOS nightly built 2026-12-06, `uname` hrev60072+2027, which is a build number (Haiku hrev60072 plus 2027 RenkuOS commits), not a date, package revision 1, x86_gcc2 hybrid, x86 `libbe.so`, 300,000 inputs): every one of 4671 unmutated DANO messages is accepted, without and with this change, as `ssize_t` is 32 bit there. `libbe.so` with the change also builds for x86_gcc2 (gcc2).

**x86_64** (Dell XPS 15 9560, RenkuOS nightly built 2026-12-08, same build number, package revision 18), with "BMessage: reject flattened messages whose fields overlap" and "BMessage: check messages converted from the other formats" applied in both cases, 200,000 inputs:

| | unmutated DANO messages accepted | DANO inputs parsed (mutated included) |
|---|---|---|
| without this change | 1095 of 3249 (those whose `what` code happens to fit) | 7805 |
| with this change | 3249 of 3249 | 12705 |

Then 124 million inputs with all three changes (8 seeds, 4 million under the guarded heap, `LD_PRELOAD=libroot_debug.so MALLOC_DEBUG=g`): all 1.9 million unmutated DANO messages accepted, no crash, no hang.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
