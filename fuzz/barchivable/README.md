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

7. BPictureButton(BMessage*): pictures missing from the archive stay NULL; Archive() used the enabled ones
   unchecked (crash; Tracker archives shelf replicants to save them) and Draw() called debugger() when
   disabled without the disabled pictures (a shelf draws its replicants). Fix: branch
   picturebutton-archive (202c61ec7d): archive what there is, draw the enabled picture instead.
8. BView::AllUnarchived(): Archive() writes "BView:layout" only for deep archives, but AllUnarchived()
   required it, so every shallow managed view archive failed AllUnarchived(); subclasses that set up in
   AllUnarchived() after BView's were half made (BMenuField: no menu bar -> crash in BWindow::AddChild).
   Fuzzer minimized it to {"class": "BMenuField", "_managed_archive": true}; a real
   Archive(&a, false) of a BMenuField gives the same. Fix: branch view-unarchive-layout (1a2f9d7b1a).
   Still open: instantiate_object() returns the object even when managed unarchiving failed (crafted
   archives can still make AllUnarchived() fail); BUnarchiver::InstantiateObject() reports it, plain
   instantiate_object() (used by BShelf) does not.
9. Standalone control layout items (BTextControl::LabelLayoutItem etc.) dereference their NULL parent in
   MinSize(). Not reached by shelves directly. Noted; the harness skips using them alone.

10. BSplitView: fSplitLayout stays NULL for an archive without a BSplitLayout (shallow, old-style - for
    which AllUnarchived() is never called - or another layout kind); Draw() crashes. Fix: branch
    splitview-archive-layout (bb7fafea63): make an empty horizontal split layout.
11. BView::AllUnarchived(): an archive naming the same child token twice (or the view itself, an
    ancestor, or the null token) made _AddChild() call debugger() ("already has a parent"). Fix: second
    commit on view-unarchive-layout (6848d49528): fail with B_BAD_DATA.
12. BTextControl: AllUnarchived() returned before _InitText() when BControl's failed (fText NULL ->
    crash in Archive()/Draw()), and _InitText() static_cast any "_input_" view. Fix: branch
    textcontrol-archive-text: always make the text view, dynamic_cast.
13. BTabView: fContainerView NULL when BView::AllUnarchived() fails (crash in MinSize()). Fix: branch
    tabview-archive-container (b9fdb05bb6).
14. BPicture(BMessage*): debugger() for version-0 ("old style") data, i.e. any archive without "_ver";
    BPictureButton archives hold BPicture archives. Fix: branch picture-archive-version (a4edd72625).
15. _BMCMenuBar_ instantiated alone: AttachedToWindow() static_cast Parent() to BMenuField (NULL ->
    crash in Draw(); another view -> type confusion). Fix: branch bmcmenubar-menufield.
16. BMenuField (second commit on menufield-archive-menu, 2c763dbe56): AllUnarchived() returned before
    _InitMenuBar() when BView's failed (bad child token) -> fMenuBar NULL -> crash in AllAttached() /
    BWindow::AddChild. Fix: set up the menu bar first.
17. BTabView (second commit on tabview-archive-container, ff0de46e3e): tab views are taken with
    B_DONT_ASSUME_OWNERSHIP and given to the tabs; on a later unarchiving error the manager deleted
    them and ~BTab freed them again (double free -> debugger). Fix: AssumeOwnership() after SetView().
18. BChannelControl/BChannelSlider: be:_m_channel_count and be:_m_value_channel unchecked (current
    channel indexes the arrays, also for writes; 1.2M channels -> minutes of work, ~2^31 -> bad_alloc
    abort). Fix: branch channelslider-archive-counts (8a7cfc915f): current channel 0 when out of
    range, Instantiate() wants 1..32 channels.
    Seen on the way, not fixed (not archive input): SetChannelCount() memcpy()s fChannelCount bytes,
    not fChannelCount * sizeof(int32).
19. BViewLayoutItem alone with a bad view token: fView NULL, MinSize() crashes. Like 9: shelves never
    use a lone layout item; the harness skips it.
Harness: crashes in other threads (e.g. the window thread) show up as HANG with a "Crashed program"
window; the syslog "DEBUGGER:"/"entered the debugger" lines say what happened.
20. BColorControl (second commit, c132c7d802): archived text controls can be half made (the manager stops
    calling AllUnarchived() after the first error), so _InitData() crashed in SetAlignment(). Fix: also
    replace text fields without a text view.
21. BSplitView (second commit, 6045228be6): when unarchiving fails, no AllUnarchived() runs at all, so
    the managed path still had no layout. Fix: the archive constructor always makes the default split
    layout; AllUnarchived() removes it before BView takes an archived one.
22. BSlider: _hashcount unchecked; > 2^30 overflowed BeginLineArray(count * 2) -> debugger(), smaller
    huge counts allocate/draw millions of lines. Fix: branch slider-hashmark-count (85ea03f581): at most
    one hash mark per pixel at the DrawSliderHashMarks() call.
23. BLayout::AllUnarchived(): items named by two layouts (double ownership -> use after free, SIGILL in
    ArchiveObject when archiving), the layout itself or an ancestor, a view's layout, or the null token.
    Fix: branch layout-archive-items (3c88b7f941): B_BAD_DATA. archtest 13 shows real nested layouts
    still unarchive; archtest 14 crashes on stock, passes fixed.
Root cause behind 12, 13, 16, 17, 20, 21: on an error the manager skips AllUnarchived() for all (ctor
phase) or the remaining objects, deletes the objects nobody adopted, and instantiate_object() still
returns the top object. A general fix (return NULL, or run every AllUnarchived()) changes ownership
in ways that need their own study: objects held with B_DONT_ASSUME_OWNERSHIP would be freed under
their holders. Kept per class for now.
Open, not fixed: instantiate_object() returns the object even when managed unarchiving failed
(AllUnarchived() errors); a general fix there interacts with how the manager deletes objects it did not
see adopted (B_DONT_ASSUME_OWNERSHIP items), so the classes above are fixed one by one instead.

Harness bugs found on the way (fixed): FindString() sets the result to NULL on failure; overlay bitmaps
must be LockBits()ed before Bits() is read (a 0x7fff _bmflags archive made one).

Harness lessons: run the fuzzing in its own thread beside app.Run() (shelves live in running apps). A
"hang" with a "debug task" thread is a debugger() call waiting for the crash dialog; syslog has the
message ("entered the debugger: ...").

Haiku master has the same code for 1-23 (checked 2026-12-12: ColorControl, Alert, ToolTip, Collator, MenuField,
PictureButton, View AllUnarchived, SplitView, TextControl, TabView, Picture, BMCPrivate, ChannelControl, ChannelSlider, Slider, Layout).
