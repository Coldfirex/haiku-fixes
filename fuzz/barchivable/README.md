# Fuzzing BArchivable instantiation (fuzz TODO item 1, second half)

Started 2026-12-12 (nvmm-audit session), after the BMessage::Unflatten fuzzing (../bmessage/).

## Why it matters

instantiate_object() makes an object of any class with an Instantiate() function in the team (and with an
"add_on" field, loads the add-on of any installed application). Archives come from other teams:

- Tracker's desktop shelf (src/kits/tracker/DeskWindow.cpp, BShelf on the desktop pose view):
  ShelfContainerViewFilter (src/kits/interface/Shelf.cpp) handles B_ARCHIVED_OBJECT whether it was dropped
  or just sent, so any app can make Tracker instantiate an archive. Dropped replicants are saved to the
  shelf file and loaded again at every start.
- Deskbar: B_ARCHIVED_OBJECT to the app goes to the status view's shelf; BDeskbar::AddItem().
- Any app reading archives from files or messages (BView children, BMenu items, BTabView tabs are
  archives inside the archive, instantiated the same way).

BShelf::_AddReplicant() keeps only BViews; other objects are leaked, not used.

## Harness: fuzzarch.cpp

- Seeds: every libbe class with Instantiate() (except BApplication, and BArchivable whose Instantiate()
  calls debugger()) instantiated from {"class": name} and archived again, plus richer real objects
  (text view with runs, list/outline views with items, menus, tabs, bitmaps, shape, picture, slider, ...).
- Mutation through the BMessage API: fields dropped, duplicated, renamed (to names the seeds use),
  retyped, extreme values per type, bytes flipped, nested archives mutated the same way, class names
  swapped; then flattened and unflattened again (only messages a sender could deliver). "add_on" always
  removed.
- Use: Archive() again; views attached to an off-screen window, sized, laid out, drawn, removed;
  bitmaps read; pictures and shapes drawn; layout items sized; loopers Quit().
- Crash handler with backtrace (addr2line), 10 s watchdog, input in fuzzarch-current-<seed>.bin.
- Build (x86_64): g++ -O1 -g -fno-omit-frame-pointer -Wall -Wno-multichar -o fuzzarch fuzzarch.cpp -lbe
- Run with a test libbe: LIBRARY_PATH=<dir with libbe.so>:/boot/system/lib ./fuzzarch <iterations> <seed>

## Findings

1. BColorControl(BMessage*): `layout`, `cellSize`, `useOffscreen` uninitialized when the fields are missing,
   and any `_layout` used; _InitData() does `256 / fColumns` -> SIGFPE with {"class": "BColorControl"}
   (found while seeding). Also "_red"/"_green"/"_blue" cast to BTextControl unchecked: missing -> NULL
   crash in SetValue(), another class -> type confusion. Crash in the constructor, so a shelf (Tracker
   desktop, Deskbar) instantiating such an archive dies. Fix: branch colorcontrol-archive-layout
   (344b47ab90: defaults, only the five layouts, dynamic_cast, new text fields if any is missing).
2. BAlert(BMessage*): fTextView = FindView("_tv_") is NULL without that child; Archive(), TextView() users
   crash. Not reached by shelves (non-views are not used). Noted.
3. BTextToolTip(BMessage*): empty ("TODO!"), fTextView uninitialized; Text(), SetText() and the destructor
   use it. Not reached by shelves. Noted.
4. BCollator(BMessage*): fICUCollator stays NULL without "loc:collator" (fallback leaked); with it, the ICU
   error is ignored (new never returns NULL, so the fallback is never used). Not reached by shelves.
   Noted.

5. BMenuField(BMessage*): the menu is added to the menu bar twice. Shallow archive: the new bar gets the
   new menu from _InitMenuBar(BMenu*, ...) and again from _AddMenu(SubmenuAt(0)). Deep archive: the
   archived bar has it already and _AddMenu() adds it again. Two items own one BMenu, so deleting the
   field calls debugger("double free"). Affects every unarchived BMenuField. Shown by a 20-line test on
   stock 2027-18: a deep archive gives a bar with 2 items instead of 1. "_mc_mb_" is also cast
   unchecked. Fix: branch menufield-archive-menu (c5f227fe3d).
6. _BMCMenuBar_::AttachedToWindow() static_casts Parent() to BMenuField: an archive with a _BMCMenuBar_
   under another view would be misused. Not confirmed yet.

Harness lessons: run the fuzzing in its own thread beside app.Run() (shelves live in running apps). A
"hang" with a "debug task" thread is a debugger() call waiting for the crash dialog; syslog has the
message ("entered the debugger: ...").

Haiku master has the same code for 1-5 (checked 2026-12-12).
