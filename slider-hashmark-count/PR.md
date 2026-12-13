Title: BSlider: draw at most one hash mark per pixel
Branch: slider-hashmark-count

Tracker's desktop and Deskbar are shelves: they call `instantiate_object()` on archives (`B_ARCHIVED_OBJECT`) from any application, and the desktop shelf reads its saved replicants back at the next start. So the archive constructors and `AllUnarchived()` of the Interface Kit read data another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with mutated archives of every libbe class that has an `Instantiate()`, used as a shelf would (attached, drawn, archived again, deleted).

`BSlider::DrawHashMarks()` passed the hash mark count unchanged to the control look, which makes a line array of twice that many lines. The count of an archived slider (`_hashcount`) is not checked: above 2^30 the line count overflowed and `BeginLineArray()` called `debugger()` ("Calling BeginLineArray with a count <= 0"), and smaller huge counts made it allocate and draw millions of lines, or throw `bad_alloc`.

More hash marks than pixels cannot be told apart, so `DrawHashMarks()` now passes at most one per pixel of the hash mark frame, and never more than 65536: the frame comes from the archive too (`_frame`), and a slider 1.6e9 pixels wide let 1.5e9 marks through. This covers both control looks and counts set with `SetHashMarkCount()` too.

Haiku master has the same code.

## Revert plan

Revert the commit. Nothing depends on it. Huge counts then stop the team again.

## How this was tested

`libbe.so` built from main f3139561f5 (the Interface Kit and archive code are unchanged up to main 466de7735f) and with all 22 archive changes, loaded through `LIBRARY_PATH`. `archtest` runs one case per process: it builds an archive (real, or real with one field changed), instantiates it as a shelf would, uses and deletes the object; a crash or a `debugger()` call shows as a missing PASS line. The fuzzer does the same with mutated archives of every libbe class that has an `Instantiate()`.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- A fuzzed managed `BSlider` archive with a huge `_hashcount`: before, `debugger()` "Calling BeginLineArray with a count <= 0" from `HaikuControlLook::DrawSliderHashMarks()`; after, no crash.
- `archtest` 44 (a real archive with hash marks on both sides, `_frame` 1.6e9 pixels wide and `_hashcount` 1.5e9, attached and drawn): before, `debugger()` "Calling BeginLineArray with a count <= 0"; with the first version of this change (one mark per pixel only), the same (found by the fuzzer, campaign 5 seed 98); after, PASS.
- A slider from a real archive with 5 hash marks on both sides (a fuzzer seed) draws as before.
- Fuzzer with all 22 archive changes (campaign 5: 28 runs of 100,000 mutated archives, 8 of 20,000 under the guarded heap): it found two more stops, both fixed in this set, and a double free that main has too and that is not fixed here (described in the BTabView PR). Its other stops replay clean or are the guarded heap refusing a 96 GiB allocation. The 100 inputs saved from earlier campaigns replay without a crash.


**32-bit**, QEMU VM, RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, not a date; package revision 1), x86_gcc2 hybrid: `libbe.so` and `archtest` built with gcc2 and with gcc 15 (x86), from main f3139561f5 and with all 22 archive changes. With the changes, `archtest` 1 to 47 pass with both compilers (15 and 16 also under the guarded heap).
- `archtest` on main (same with both compilers unless noted): 44, `debugger()` "Calling BeginLineArray with a count <= 0". With the changes, all pass with both compilers.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
