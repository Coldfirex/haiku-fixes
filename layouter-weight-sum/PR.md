Title: SimpleLayouter: count unusable weights as 0
Branch: layouter-weight-sum

Archives are not only read from an application's own files. Tracker's desktop and Deskbar are shelves: they take a `B_ARCHIVED_OBJECT` message from any application and call `instantiate_object()` on it (the desktop shelf also saves its replicants and reads them back at the next start). So the archive constructors and `AllUnarchived()` of the Interface Kit classes read data that another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with archives of every libbe class that has an `Instantiate()`, mutated, and then used as a shelf would (attached to a window, drawn, archived again, deleted).

`SimpleLayouter::_CalculateSumWeight()` scales the float weights of the elements to integers, whose sum `_LayoutStandard()` and `DistributeSize()` divide by. The weights in `BGroupLayout`, `BSplitLayout` and `BGridLayout` archives (item, row and column weights) are read unchecked. One weight that is not a number makes the scale NaN, and every scaled weight `INT64_MIN` on x86: for an even number of elements the sum wraps to 0, and laying out the view divides by zero (`SIGFPE`). On 32-bit the sum is returned as a 32-bit `long`, which is 0 for any number of them. Infinite weights do the same, and negative weights that cancel the others out can leave a sum that rounds to 0. A fuzzed `BGroupView` archive with a NaN weight crashed this way.

Now negative, infinite and NaN weights count as 0, as `ComplexLayouter::SetWeight()` already does for negative ones (it passes its weights to `DistributeSize()`), and the layouter falls back to equal weights whenever the integer sum is 0, not only when the float sum is. Layouts with weights of 0 or more lay out as before.

Haiku master has the same code.

## Revert plan

Revert the commit. Nothing depends on it. Archives with such weights then crash the team again when the view is laid out.

## How this was tested

All runs use `libbe.so` built from main f3139561f5 (main has not changed the Interface Kit or the archive code since; the branch merges cleanly with main 466de7735f), alone and with all 22 archive changes, loaded through `LIBRARY_PATH` (nothing installed). `archtest` is a small program that runs one case per process: it builds an archive (a real one, or a real one with one field changed), instantiates it as a shelf would, uses the object and deletes it; a crash or a `debugger()` call shows as a missing PASS line and a syslog entry. The fuzzer mutates archives of every libbe class with an `Instantiate()` and uses each object the same way.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- `archtest` 45 (a real deep archive of a `BGroupView` holding two plain views, both item weights NaN; attached, laid out at 300 x 200, drawn): before, `Divide error`; after, PASS.
- `archtest` 46 (the same with both weights infinite): before, `Divide error`; after, PASS.
- `archtest` 47 (a `BSplitView` holding two plain views, both item weights NaN): before, `Divide error`; after, PASS.
- The fuzzed archive (campaign 5 seed 127: a `BGroupView` with item weights 1 and NaN): before, `SIGFPE` in `SimpleLayouter::_LayoutStandard()`, on main too; after, no crash.
- Fuzzer with all 22 archive changes: campaign 5, 100,000 mutated archives per seed: seeds 91-98 with the first 21 changes, 98-100, 111 and 121-128 with the final BSlider change, and 127 and 141-147 with all 22. It found two stops that this set now fixes: BSlider hash marks with a huge archived frame (seed 98) and layout weights that are not numbers (seed 127). Seed 143 found a double free of a tab view's page view claimed by two objects of the archive; main has it too, and it is not fixed here. Seeds 92 and 111 and two guarded-heap runs were stopped by the 10 second watchdog while waiting for the app_server (another fuzzing run was drawing on the same desktop); their inputs replay clean. Three guarded-heap runs (20,000 archives each) stopped at a 96 GiB allocation from a fuzzed nested message, which the normal heap refuses (`B_NO_MEMORY`); three ran clean. All 100 inputs saved from earlier campaigns (crashes and stops on main) replay without a crash.


32BIT-TBD

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
