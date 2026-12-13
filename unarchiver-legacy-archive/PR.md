Title: BUnarchiver: no debugger() call for an archive without a manager
Branch: unarchiver-legacy-archive

Archives are not only read from an application's own files. Tracker's desktop and Deskbar are shelves: they take a `B_ARCHIVED_OBJECT` message from any application and call `instantiate_object()` on it (the desktop shelf also saves its replicants and reads them back at the next start). So the archive constructors and `AllUnarchived()` of the Interface Kit classes read data that another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with archives of every libbe class that has an `Instantiate()`, mutated, and then used as a shelf would (attached to a window, drawn, archived again, deleted).

An archive is managed when it has the `_managed_archive` bool. A `BUnarchiver` for one that does not has no manager, and `GetObject()`, `IsInstantiated()`, `AssumeOwnership()` and `RelinquishOwnership()` then called `debugger()` ("BUnarchiver used with legacy or unprepared archive."). That check helps a programmer who uses a `BUnarchiver` on an old style archive by mistake, but classes whose archive constructors look up other objects (`BLayout`, `BViewLayoutItem` and others) do that for every archive they get. So an archive with the field names of a managed one but without the managed field (or with it as another type than bool) stopped the team in the debugger: a `BCardLayout` archive whose `_managed_archive` was a `BPoint` did it in the fuzzer.

Without a manager there are no objects to find: `GetObject()` (and so `FindObject()` and `EnsureUnarchived()`) now fails with `B_BAD_DATA`, `IsInstantiated()` returns false, and the ownership calls do nothing. The constructors then go on as they do when a field is missing. `RegisterArchivable()` is unchanged: `BArchivable` calls it only for managed archives. A program that uses a `BUnarchiver` with its own old style archive by mistake now gets the error instead of the debugger.

Haiku master has the same code.

## Revert plan

Revert the commit. Nothing depends on it. Such archives then stop the team in the debugger again.

## How this was tested

TESTS-TBD

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
