Title: BChannelSlider: check the channels an archive gives
Branch: channelslider-archive-counts

Tracker's desktop and Deskbar are shelves: they call `instantiate_object()` on archives (`B_ARCHIVED_OBJECT`) from any application, and the desktop shelf reads its saved replicants back at the next start. So the archive constructors and `AllUnarchived()` of the Interface Kit read data another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with mutated archives of every libbe class that has an `Instantiate()`, used as a shelf would (attached, drawn, archived again, deleted).

The archive constructor of `BChannelControl` took the channel count and the current channel from the archive unchecked:

- The current channel indexes the per-channel arrays, also for writes (`SetValue()`, the slider's mouse tracking), so a value outside the archived channels read and wrote outside them. Now it is set to channel 0 then.
- The count sizes three arrays and the loops over them; a fuzzed archive with 1,179,660 channels made the slider work for so long that the fuzzer reported a hang, and a count near 2^31 throws `bad_alloc` out of the constructor. `BChannelControl` is abstract and `BChannelSlider` is its only subclass in libbe, so `BChannelSlider::Instantiate()` now refuses an archive that does not have 1 to 32 channels, the number `MaxChannelCount()` returns (now from one constant).

Not changed, seen on the way: `SetChannelCount()` copies `fChannelCount` bytes when it grows the arrays, not `fChannelCount * sizeof(int32)`.

Haiku master has the same code.

## Revert plan

Revert the commit. Nothing depends on it. Such archives are then accepted again.

## How this was tested

`libbe.so` built from main f3139561f5 (the Interface Kit and archive code are unchanged up to main 466de7735f) and with all 22 archive changes, loaded through `LIBRARY_PATH`. `archtest` runs one case per process: it builds an archive (real, or real with one field changed), instantiates it as a shelf would, uses and deletes the object; a crash or a `debugger()` call shows as a missing PASS line. The fuzzer does the same with mutated archives of every libbe class that has an `Instantiate()`.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- The fuzzed archive with 1,179,660 channels: before, the fuzzer's 10 second watchdog fired (stock and with the other changes); after, it is refused, no hang.
- A real archive of a four-channel slider (a fuzzer seed) still instantiates, draws and archives again.
- Fuzzer with all 22 archive changes (campaign 5: 28 runs of 100,000 mutated archives, 8 of 20,000 under the guarded heap): it found two more stops, both fixed in this set, and a double free that main has too and that is not fixed here (described in the BTabView PR). Its other stops replay clean or are the guarded heap refusing a 96 GiB allocation. The 100 inputs saved from earlier campaigns replay without a crash.


**32-bit**, QEMU VM, RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, not a date; package revision 1), x86_gcc2 hybrid: `libbe.so` and `archtest` built with gcc2 and with gcc 15 (x86), from main f3139561f5 and with all 22 archive changes. With the changes, `archtest` 1 to 47 pass with both compilers (15 and 16 also under the guarded heap).
- The fuzzed inputs were run on x86_64 only.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
