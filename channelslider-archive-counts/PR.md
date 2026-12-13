Title: BChannelSlider: check the channels an archive gives
Branch: channelslider-archive-counts

Archives are not only read from an application's own files. Tracker's desktop and Deskbar are shelves: they take a `B_ARCHIVED_OBJECT` message from any application and call `instantiate_object()` on it (the desktop shelf also saves its replicants and reads them back at the next start). So the archive constructors and `AllUnarchived()` of the Interface Kit classes read data that another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with archives of every libbe class that has an `Instantiate()`, mutated, and then used as a shelf would (attached to a window, drawn, archived again, deleted).

The archive constructor of `BChannelControl` took the channel count and the current channel from the archive unchecked:

- The current channel indexes the per-channel arrays, also for writes (`SetValue()`, the slider's mouse tracking), so a value outside the archived channels read and wrote outside them. Now it is set to channel 0 then.
- The count sizes three arrays and the loops over them; a fuzzed archive with 1,179,660 channels made the slider work for so long that the fuzzer reported a hang, and a count near 2^31 throws `bad_alloc` out of the constructor. `BChannelControl` is abstract and `BChannelSlider` is its only subclass in libbe, so `BChannelSlider::Instantiate()` now refuses an archive that does not have 1 to 32 channels, the number `MaxChannelCount()` returns (now from one constant).

Not changed, seen on the way: `SetChannelCount()` copies `fChannelCount` bytes when it grows the arrays, not `fChannelCount * sizeof(int32)`.

Haiku master has the same code.

## Revert plan

Revert the commit. Nothing depends on it. Such archives are then accepted again.

## How this was tested

All runs use `libbe.so` built from main f3139561f5, alone and with this change, loaded through `LIBRARY_PATH` (nothing installed). `archtest` is a small program that runs one case per process: it builds an archive (a real one, or a real one with one field changed), instantiates it as a shelf would, uses the object and deletes it; a crash or a `debugger()` call shows as a missing PASS line and a syslog entry. The fuzzer mutates archives of every libbe class with an `Instantiate()` and uses each object the same way.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- The fuzzed archive with 1,179,660 channels: before, the fuzzer's 10 second watchdog fired (stock and with the other changes); after, it is refused, no hang.
- A real archive of a four-channel slider (a fuzzer seed) still instantiates, draws and archives again.
- Fuzzer with all twelve archive changes: CAMPAIGN-TBD

**32-bit**, QEMU VM, RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, not a date; package revision 1), x86_gcc2 hybrid: `libbe.so` for x86_gcc2 (gcc2) and x86 (gcc 15) built from main and from main with all twelve archive changes; `archtest` built with each compiler. `archtest` 1 to 14 pass with all twelve changes on both; the fuzzed input was run on x86_64 only.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
