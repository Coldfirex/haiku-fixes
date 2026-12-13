Title: SimpleLayouter: count unusable weights as 0
Branch: layouter-weight-sum

Tracker's desktop and Deskbar are shelves: they call `instantiate_object()` on archives (`B_ARCHIVED_OBJECT`) from any application, and the desktop shelf reads its saved replicants back at the next start. So the archive constructors and `AllUnarchived()` of the Interface Kit read data another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with mutated archives of every libbe class that has an `Instantiate()`, used as a shelf would (attached, drawn, archived again, deleted).

`SimpleLayouter::_CalculateSumWeight()` scales the float weights of the elements to integers, whose sum `_LayoutStandard()` and `DistributeSize()` divide by. The weights in `BGroupLayout`, `BSplitLayout` and `BGridLayout` archives (item, row and column weights) are read unchecked. One weight that is not a number makes the scale NaN, and every scaled weight `INT64_MIN` on x86: for an even number of elements the sum wraps to 0, and laying out the view divides by zero (`SIGFPE`). On 32-bit the sum is returned as a 32-bit `long`, which is 0 for any number of them. Infinite weights do the same, and negative weights that cancel the others out can leave a sum that rounds to 0. A fuzzed `BGroupView` archive with a NaN weight crashed this way.

Now negative, infinite and NaN weights count as 0, as `ComplexLayouter::SetWeight()` already does for negative ones (it passes its weights to `DistributeSize()`), and the layouter falls back to equal weights whenever the integer sum is 0, not only when the float sum is. Layouts with weights of 0 or more lay out as before.

Haiku master has the same code.

## Revert plan

Revert the commit. Nothing depends on it. Archives with such weights then crash the team again when the view is laid out.

## How this was tested

`libbe.so` built from main f3139561f5 (the Interface Kit and archive code are unchanged up to main 466de7735f) and with all 22 archive changes, loaded through `LIBRARY_PATH`. `archtest` runs one case per process: it builds an archive (real, or real with one field changed), instantiates it as a shelf would, uses and deletes the object; a crash or a `debugger()` call shows as a missing PASS line. The fuzzer does the same with mutated archives of every libbe class that has an `Instantiate()`.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- `archtest` 45 (a real deep archive of a `BGroupView` holding two plain views, both item weights NaN; attached, laid out at 300 x 200, drawn): before, `Divide error`; after, PASS.
- `archtest` 46 (the same with both weights infinite): before, `Divide error`; after, PASS.
- `archtest` 47 (a `BSplitView` holding two plain views, both item weights NaN): before, `Divide error`; after, PASS.
- The fuzzed archive (campaign 5 seed 127: a `BGroupView` with item weights 1 and NaN): before, `SIGFPE` in `SimpleLayouter::_LayoutStandard()`, on main too; after, no crash.
- Fuzzer with all 22 archive changes (campaign 5: 28 runs of 100,000 mutated archives, 8 of 20,000 under the guarded heap): it found two more stops, both fixed in this set, and a double free that main has too and that is not fixed here (described in the BTabView PR). Its other stops replay clean or are the guarded heap refusing a 96 GiB allocation. The 100 inputs saved from earlier campaigns replay without a crash.


**32-bit**, QEMU VM, RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, not a date; package revision 1), x86_gcc2 hybrid: `libbe.so` and `archtest` built with gcc2 and with gcc 15 (x86), from main f3139561f5 and with all 22 archive changes. With the changes, `archtest` 1 to 47 pass with both compilers (15 and 16 also under the guarded heap).
- `archtest` on main (same with both compilers unless noted): 45, `Divide error`; 46, `Divide error`; 47, `Divide error`. With the changes, all pass with both compilers.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
