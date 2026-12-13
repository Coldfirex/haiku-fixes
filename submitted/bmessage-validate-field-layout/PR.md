Title: BMessage: reject flattened messages whose fields overlap
Branch: bmessage-validate-field-layout

Any team can write a flattened message to a looper's port, and `BMessage::Unflatten()` checks it with `_ValidateMessage()` (#892). That check makes sure each field's name and data lie inside the message data, but not that the fields leave each other alone: two fields can claim the same bytes.

BMessage keeps the names and data of its fields back to back, in field order, and its editing code relies on that. When a field is removed or grows, `_ResizeData()` moves the data after it and `_UpdateOffsets()` shifts the offset of every field that starts after it by the size of the change. With overlapping fields, a field that starts inside the removed range is shifted below zero: its `uint32` offset wraps around and points about 4 GB past the data. The next lookup by name (`_FindField()`, used by every `Find*()`, `Add*()`, `Replace*()` and `Remove*()`) reads there, and adding data to that field writes there.

So a crafted message is harmless until the receiving handler changes it, which handlers do all the time (adding a field before passing a message on, removing one they consumed). Found by fuzzing `BMessage::Unflatten()`: a message whose first field claimed 128 bytes of data, covering the next three fields, passed validation, and `RemoveName()` of the first field crashed in `strncmp()` at an address 4 GB past the data.

This change requires each field to start where the previous one ends, and the last one to end at the end of the data. That is exactly how BMessage writes messages (`_AddField()` appends at the end of the data; `_ResizeData()` keeps the layout), and the copy of BMessage in the build tools, which writes the messages stored in resources and attributes, uses the same code. No other code writes this format.

Haiku master checks only each field's bounds, and has the same editing code.

## Revert plan

Revert the commit. Nothing depends on it. Messages with overlapping fields are then accepted again.

## How this was tested

All runs use `libbe.so` built from main f3139561f5, loaded through `LIBRARY_PATH` by a fuzzer for `BMessage::Unflatten()` (nothing installed). The fuzzer writes random valid messages in every format `Unflatten()` accepts, mutates them, unflattens them and then uses the result as applications do: every `GetInfo()`/`FindData()` (touching every byte) and typed `Find*()`, nested `FindMessage()`, `GetCurrentSpecifier()`, a copy, a `Flatten()`/`Unflatten()` round trip, and `AddInt32()`/`RemoveData()`/`RemoveName()` on a copy. One input in eight is left unmutated and has to be accepted. Port writes, port owner changes and area transfers are stubbed out in the fuzzer while an input is in use, since a message can name any port for its reply.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18):
- Before: seed 1 crashed at input 28042, in `strncmp()` from `RemoveName()`, at an address about 4 GB past the data. The input is a 2787 byte native message whose first field claims 128 bytes of data, covering the next three fields; it is accepted, and removing the first field wraps the second field's offset.
- After: that input is rejected with `B_BAD_VALUE`. 88 million inputs (this change and "BMessage: check messages converted from the other formats", 8 seeds, 8 million of them under the guarded heap, `LD_PRELOAD=libroot_debug.so MALLOC_DEBUG=g`) and another 124 million with "MessageAdapter: read the 32 bit sizes of the DANO format on 64 bit" as well: no crash, no hang.
- No valid message is refused: all 6.6 million unmutated native messages in those runs were accepted.

**32-bit**, QEMU VM, RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, not a date; package revision 1), x86_gcc2 hybrid: `libbe.so` builds for x86_gcc2 (gcc2) and x86 (gcc 15) from main and from main with the three changes. The crashing input does not crash the old code on 32-bit: the wrapped offset added to a 32 bit pointer wraps too and points just before the data, a wrong read that the guarded heap, which guards the end of allocations, does not catch. With the change it is rejected on both. Fuzzer runs with the change: x86 300,000 inputs plus 150,000 under the guarded heap, and gcc2 (inside a VM snapshot, as there the fuzzer cannot stub out the port writes; rolled back afterwards) about 21,000 inputs in all, as each run stopped with a hang after a few thousand (see the note in "BMessage: check messages converted from the other formats"): no crash.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
