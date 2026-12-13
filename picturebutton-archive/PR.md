Title: BPictureButton: work without pictures from an archive
Branch: picturebutton-archive

Archives are not only read from an application's own files. Tracker's desktop and Deskbar are shelves: they take a `B_ARCHIVED_OBJECT` message from any application and call `instantiate_object()` on it (the desktop shelf also saves its replicants and reads them back at the next start). So the archive constructors and `AllUnarchived()` of the Interface Kit classes read data that another team wrote, and a bad archive crashes or stops Tracker or Deskbar. Found by fuzzing `instantiate_object()` with archives of every libbe class that has an `Instantiate()`, mutated, and then used as a shelf would (attached to a window, drawn, archived again, deleted).

The archive constructor of `BPictureButton` takes the pictures that are in the archive and leaves the others NULL. Two places assumed them:

- `Archive()` archived the two enabled pictures without a NULL check, so archiving such a button again (which Tracker does to save its desktop replicants) crashed.
- `Draw()` called `debugger()` ("Need to set the 'disabled' pictures") for a disabled button without disabled pictures, which stopped the team: a shelf draws its replicants.

Now `Archive()` archives the pictures there are, and a disabled button without disabled pictures draws its enabled ones (`DrawPicture(NULL)` draws nothing). The documentation of BPictureButton does not mention the `debugger()` call.

Haiku master has the same code.

## Revert plan

Revert the commit. Nothing depends on it. Such buttons then stop the team again.

## How this was tested

All runs use `libbe.so` built from main f3139561f5, alone and with this change, loaded through `LIBRARY_PATH` (nothing installed). `archtest` is a small program that runs one case per process: it builds an archive (a real one, or a real one with one field changed), instantiates it as a shelf would, uses the object and deletes it; a crash or a `debugger()` call shows as a missing PASS line and a syslog entry. The fuzzer mutates archives of every libbe class with an `Instantiate()` and uses each object the same way.

**x86_64**, Dell XPS 15 9560 (i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18).
- `archtest` 6 (an archive with only `class`, archived again): before, segment violation in `Archive()`; after, PASS.
- `archtest` 7 (a real archive without the disabled pictures, disabled and drawn): before, `debugger()` "Need to set the 'disabled' pictures"; after, PASS.
- Fuzzer with all twelve archive changes: CAMPAIGN-TBD

**32-bit**, QEMU VM, RenkuOS nightly built 2026-12-06 (`uname`: hrev60072+2027, a build number, not a date; package revision 1), x86_gcc2 hybrid: `libbe.so` for x86_gcc2 (gcc2) and x86 (gcc 15) built from main and from main with all twelve archive changes; `archtest` built with each compiler. Cases 6 and 7: segment violation and `debugger()` before, PASS after, on both.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
