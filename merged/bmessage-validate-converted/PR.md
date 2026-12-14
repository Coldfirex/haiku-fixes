Title: BMessage: check messages converted from the other formats
Branch: bmessage-validate-converted

`BMessage::Unflatten()` checks native flattened messages with `_ValidateMessage()` (#892). Messages in the other formats it accepts, R5, DANO and KMessage (which the kernel and the registrar send), go to `MessageAdapter`, which bounds the format's own sizes (#913, #938) and then adds each item with `AddData()`. `AddData()` takes any data, so the result was never checked: a `B_STRING_TYPE` item without a terminating null, or an empty one, was accepted. `FindString()` returns such an item as a C string, and `strlen()`, `BString` and everything else that uses it read past the end of the data.

Found by fuzzing `BMessage::Unflatten()`: an R5 message with an unterminated string crashed in `strlen()` after `FindString()` (on 32-bit also without the guarded heap). The same messages could not be unflattened again after `Flatten()`, since the native check rejects what the conversion let through; the fuzzer's flatten/unflatten round trip failed for R5 and KMessage messages for that reason.

This change runs `_ValidateMessage()` on the converted message, in all three `Unflatten()` variants, so all formats get the same checks. The conversions build the message with `AddData()`, so the layout checks always pass for them; the string checks are the ones that matter. Fields with no items, which the R5 conversion skips since #914, never become fields, so they are still accepted.

Haiku master has the same code.

## Revert plan

Revert the commit. Nothing depends on it. Converted messages are then used without the check again.

## How this was tested

All runs use `libbe.so` built from main f3139561f5, loaded through `LIBRARY_PATH` by a fuzzer for `BMessage::Unflatten()` (nothing installed). The fuzzer writes random valid messages in every format `Unflatten()` accepts (native, R5, DANO, KMessage), mutates them, unflattens them and then uses the result as applications do: every `GetInfo()`/`FindData()` (touching every byte) and typed `Find*()` including `FindString()` + `strlen()`, nested `FindMessage()`, a copy, a `Flatten()`/`Unflatten()` round trip, and `AddInt32()`/`RemoveData()`/`RemoveName()` on a copy. One input in eight is left unmutated and has to be accepted. Port writes, port owner changes and area transfers are stubbed out in the fuzzer while an input is in use, since a message can name any port for its reply.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18):
- Before: under the guarded heap (`LD_PRELOAD=libroot_debug.so MALLOC_DEBUG=g`), seed 2 crashed at input 3703 in `strlen()` on a string from an 862 byte R5 message; on 32-bit it crashes the old code also without the guarded heap (below). The round trip failed for R5 and KMessage messages.
- After: that input is accepted no more (`B_BAD_VALUE`); no round trip failure. 88 million inputs with this change and "BMessage: reject flattened messages whose fields overlap" (8 seeds, 8 million under the guarded heap), and 124 million with "MessageAdapter: read the 32 bit sizes of the DANO format on 64 bit" as well: no crash, no hang.
- No valid message is refused: all 3.3 million unmutated R5 and 3.3 million unmutated KMessage messages were accepted, and all 1.9 million DANO ones with the DANO change.

**32-bit**, QEMU VM, RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, not a date; package revision 1), x86_gcc2 hybrid: `libbe.so` built for x86_gcc2 (gcc2) and x86 (gcc 15), from main and from main with the three changes.
- x86, 300,000 inputs: before, the R5 input crashes and the round trip fails 250 times (84 R5, 103 DANO, 63 KMessage); after, no crash and no failure; every unmutated R5, DANO and KMessage message accepted. Another 150,000 inputs under the guarded heap with the change: no crash.
- gcc2: the R5 input crashes the old code with and without the guarded heap, and not the new one. Fuzzer runs inside a VM snapshot (gcc2 binaries cannot stub out the port writes; rolled back afterwards): round trip failures before (2 to 47 per run), none after; no crash.

Unrelated to this change: every gcc2 run, stock and changed, stopped with a hang after a few thousand inputs. The inputs were lost with the snapshot, so this was not analysed; the likely cause is that a message that asks for a reply makes the receiver send `B_NO_REPLY` when it is destroyed, emptied or rejected, without a timeout, so a reply port that is full and never read blocks the thread for good (on the other builds the fuzzer stubs these writes out, and no run hung).

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
