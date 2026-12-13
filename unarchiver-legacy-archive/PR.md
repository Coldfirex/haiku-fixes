Title: BUnarchiver: no debugger() call for an archive without a manager
Branch: unarchiver-legacy-archive

Tracker's desktop and Deskbar are shelves: they call `instantiate_object()` on archives (`B_ARCHIVED_OBJECT`) from any application, and the desktop shelf reads its saved replicants back at the next start. So the archive constructors and `AllUnarchived()` of the Interface Kit read data another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with mutated archives of every libbe class that has an `Instantiate()`, used as a shelf would (attached, drawn, archived again, deleted).

An archive is managed when it has the `_managed_archive` bool. A `BUnarchiver` for one that does not has no manager, and `GetObject()`, `IsInstantiated()`, `AssumeOwnership()` and `RelinquishOwnership()` then called `debugger()` ("BUnarchiver used with legacy or unprepared archive."). That check helps a programmer who uses a `BUnarchiver` on an old style archive by mistake, but classes whose archive constructors look up other objects (`BLayout`, `BViewLayoutItem` and others) do that for every archive they get. So an archive with the field names of a managed one but without the managed field (or with it as another type than bool) stopped the team in the debugger: a `BCardLayout` archive whose `_managed_archive` was a `BPoint` did it in the fuzzer.

Without a manager there are no objects to find: `GetObject()` (and so `FindObject()` and `EnsureUnarchived()`) now fails with `B_BAD_DATA`, `IsInstantiated()` returns false, and the ownership calls do nothing. The constructors then go on as they do when a field is missing. `RegisterArchivable()` is unchanged: `BArchivable` calls it only for managed archives. A program that uses a `BUnarchiver` with its own old style archive by mistake now gets the error instead of the debugger.

Haiku master has the same code.

## Revert plan

Revert the commit. Nothing depends on it. Such archives then stop the team in the debugger again.

## How this was tested

`libbe.so` built from main f3139561f5 (the Interface Kit and archive code are unchanged up to main 466de7735f) and with all 22 archive changes, loaded through `LIBRARY_PATH`. `archtest` runs one case per process: it builds an archive (real, or real with one field changed), instantiates it as a shelf would, uses and deletes the object; a crash or a `debugger()` call shows as a missing PASS line. The fuzzer does the same with mutated archives of every libbe class that has an `Instantiate()`.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- `archtest` 32, 33 (a BCardLayout archive and a BViewLayoutItem archive without the managed field): before, `debugger()` "BUnarchiver used with legacy or unprepared archive."; after, instantiated and deleted.
- Fuzzer with all 22 archive changes (campaign 5: 28 runs of 100,000 mutated archives, 8 of 20,000 under the guarded heap): it found two more stops, both fixed in this set, and a double free that main has too and that is not fixed here (described in the BTabView PR). Its other stops replay clean or are the guarded heap refusing a 96 GiB allocation. The 100 inputs saved from earlier campaigns replay without a crash.


**32-bit**, QEMU VM, RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, not a date; package revision 1), x86_gcc2 hybrid: `libbe.so` and `archtest` built with gcc2 and with gcc 15 (x86), from main f3139561f5 and with all 22 archive changes. With the changes, `archtest` 1 to 47 pass with both compilers (15 and 16 also under the guarded heap).
- `archtest` on main (same with both compilers unless noted): 32, no result in 20 s (gcc2), `debugger()` "BUnarchiver used with legacy or unprepared archive." (x86); 33, `debugger()` "BUnarchiver used with legacy or unprepared archive.". With the changes, all pass with both compilers.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
