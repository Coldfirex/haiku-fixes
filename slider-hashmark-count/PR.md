Title: BSlider: draw at most one hash mark per pixel
Branch: slider-hashmark-count

Archives are not only read from an application's own files. Tracker's desktop and Deskbar are shelves: they take a `B_ARCHIVED_OBJECT` message from any application and call `instantiate_object()` on it (the desktop shelf also saves its replicants and reads them back at the next start). So the archive constructors and `AllUnarchived()` of the Interface Kit classes read data that another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with archives of every libbe class that has an `Instantiate()`, mutated, and then used as a shelf would (attached to a window, drawn, archived again, deleted).

`BSlider::DrawHashMarks()` passed the hash mark count unchanged to the control look, which makes a line array of twice that many lines. The count of an archived slider (`_hashcount`) is not checked: above 2^30 the line count overflowed and `BeginLineArray()` called `debugger()` ("Calling BeginLineArray with a count <= 0"), and smaller huge counts made it allocate and draw millions of lines, or throw `bad_alloc`.

More hash marks than pixels cannot be told apart, so `DrawHashMarks()` now passes at most one per pixel of the hash mark frame, and never more than 65536: the frame comes from the archive too (`_frame`), and a slider 1.6e9 pixels wide let 1.5e9 marks through. This covers both control looks and counts set with `SetHashMarkCount()` too.

Haiku master has the same code.

## Revert plan

Revert the commit. Nothing depends on it. Huge counts then stop the team again.

## How this was tested

All runs use `libbe.so` built from main f3139561f5 (main has not changed the Interface Kit or the archive code since; the branch merges cleanly with main 466de7735f), alone, with this change and with all 21 archive changes, loaded through `LIBRARY_PATH` (nothing installed). `archtest` is a small program that runs one case per process: it builds an archive (a real one, or a real one with one field changed), instantiates it as a shelf would, uses the object and deletes it; a crash or a `debugger()` call shows as a missing PASS line and a syslog entry. The fuzzer mutates archives of every libbe class with an `Instantiate()` and uses each object the same way.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- A fuzzed managed `BSlider` archive with a huge `_hashcount`: before, `debugger()` "Calling BeginLineArray with a count <= 0" from `HaikuControlLook::DrawSliderHashMarks()`; after, no crash.
- `archtest` 44 (a real archive with hash marks on both sides, `_frame` 1.6e9 pixels wide and `_hashcount` 1.5e9, attached and drawn): before, `debugger()` "Calling BeginLineArray with a count <= 0"; with the first version of this change (one mark per pixel only), the same (found by the fuzzer, campaign 5 seed 98); after, PASS.
- A slider from a real archive with 5 hash marks on both sides (a fuzzer seed) draws as before.
- Fuzzer with all 21 archive changes: campaign 5, seeds 91-98 and (with the final BSlider change) 98-100 and 111, 100,000 mutated archives each: seed 98 found the BSlider stop fixed in slider-hashmark-count, and nothing else crashed or called `debugger()` in libbe. Seeds 92 and 111 and two runs under the guarded heap were stopped by the 10 second watchdog while waiting for the app_server (another fuzzing run was drawing on the same desktop); their inputs replay clean. Two guarded-heap runs stopped at a 96 GiB allocation from a fuzzed nested message, which the normal heap refuses (`B_NO_MEMORY`). All 97 inputs saved from earlier campaigns (crashes and stops on main) replay without a crash.

32BIT-TBD

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
