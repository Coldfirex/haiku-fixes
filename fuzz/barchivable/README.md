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
   MinSize(). Not reached by shelves directly. Noted; the harness skips using them alone. (Through a
   layout they are: finding 37.)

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

Found by the 2026-12-13 campaign with libfix16 (all of the above fixed; 8 seeds x 100k, 2 guarded
seeds x 20k; most seeds stopped at their first finding):
24. BUnarchiver::FindObject<T>()/GetObject<T>(): a failed cast gave up ownership, also one taken
    before. An archive naming a view's child token also as its "BView:layout" made the child
    un-adopted, deleted on the error, and still the child (use after free: BTextControl crash in
    TextGapBuffer::FindChar() from AttachedToWindow(), seed 14; BMenuField::MinSize(), seed 16).
    Fix: branch unarchiver-cast-ownership (444451cadb): look up without ownership, take it after
    the cast succeeded. archtest 16.
25. BMenu attached to an ordinary window (a BMenu replicant on a shelf): _UpdateWindowViewSize()
    and _Track() static_cast Window() to BMenuWindow; reads past the BWindow (SIGILL in
    BMenuWindow::DetachScrollers() under the guarded heap, guarded seeds 21 and 22). Fix: branch
    menu-window-cast (253822cfeb): dynamic_cast. archtest 15.
26. BTextControl, BMenuField, BTabView whose AllUnarchived() is never called (an error elsewhere in
    the archive): no text view / menu bar / container view. Seed 11: a BColorControl's extra
    BTextControl child, crash in BTextControl::Archive(). Fix: one more commit on each branch
    (textcontrol 64225df092, menufield cd885d1ce4, tabview 469172fd2a): the archive constructor
    makes the part, AllUnarchived() removes it before the archived one is taken (as BSplitView).
    archtest 17-19.
27. BTabView: the archive can name the tab view itself as a tab's view (views loop, hang: seed 13),
    a view twice, a child of another view, or a tab twice. Fix: tabview 107a306ba4 (B_BAD_DATA).
    archtest 20, 23.
28. BTabView::AllUnarchived() never set the tabs' tab view (AddTab() does): BTab::SetEnabled() on an
    unarchived tab with a view calls Invalidate() on NULL, real archives too. Fix: tabview
    c0879847db. archtest 24.
29. BGridLayout::ItemUnarchived(): item column/row/spans unchecked. 25 million columns: hang (seed
    12); column + span overflowing int32: the grid is not resized and the item is entered past the
    grid array. Fix: branch gridlayout-archive-dimensions (8ef1c52550): non-negative position, spans
    >= 1 (first version: at most 1024 * 1024 cells). archtest 21, 22.
    Follow-up (8af59dc354 -> 1113266603 after the rebase): ItemRemoved() cleared cells with the
    unchecked dimensions too; the item now keeps width/height 0 until it is in the grid. And the
    layout time grows with the cube of the columns/rows (gridtime: 512 columns 0.27 s; an item
    spanning 2050 columns, campaign 2 seed 37: 44 s in archtest 28 on main): the limit is now 256
    columns and 256 rows (77e068de4b, amended; 25 ms). archtest 21, 22, 28.
Regression found by campaign 2 (2026-12-13, libfix19: 8 seeds x 100k, 2 guarded x 20k): the
placeholder text view / menu bar of 26 was looked up with FindView(), which searches descendants
too: a BTextControl nested in another took the inner one's, which the inner one then freed (crash
in BTextView::LineBuffer::OffsetToLine() from BTextControl::SetText(), seeds 31-36, 38). Fixed in
the placeholder commits (textcontrol daec5ef62c, menufield 7f6edc188f): own children only.
archtest 26, 27 (27 also crashes main: double free).
Found by campaign 3 (2026-12-13, libfix21 = all of the above; seeds 51-58 x 100k, guarded 61-62):
30. BView::~BView() removes and deletes the view's layout items only if the view has a parent with
    a layout; any other view leaves its items in their layouts pointing at freed memory. Archives:
    a view no parent adopted (missing from "_views") but named by a layout item is deleted when
    the layout's AllUnarchived() fails (BSplitLayout with one weight for two items: crash in
    BSplitLayout::_ValidateMinMax(), seeds 51, 52; BGroupLayout naming a missing item: crash in
    BTwoDimensionalLayout::LocalLayouter::AddConstraints(), seeds 54, 56, 57). Not through the
    API: AddItem() makes the view a child of the target (archtest 29). All crash on main
    too. Fix: branch view-delete-layout-items (2b2141ebe6): a deleted view always takes its items
    with it; RemoveSelf() unchanged; 51-57 replay clean on libfix22. archtest 30. Seeds 55 and 58 (ui_color() from
    BView(BMessage*), address 0x6000xxxx, as seed 15) replay clean.
Found by campaign 4 (2026-12-13, libfix22 = all of the above; seeds 71-78 x 100k, guarded 81-82):
31. BLayout::AllUnarchived() adopted a BViewLayoutItem whose view token named no view (fView NULL;
    the item's own AllUnarchived() fails, but it runs after the layout's): BCardLayout::ItemAdded()
    hides it (crash in BViewLayoutItem::SetVisible(), seeds 74, 75), the grid/group layouts size it
    (BViewLayoutItem::IsVisible() from CompoundLayouter::_AddConstraints(), seed 77). All crash main
    too. Fix: second commit on layout-archive-items (eae4119324): B_BAD_DATA for such an item.
    archtest 31.
32. BUnarchiver without a manager (an archive without the "_managed_archive" bool, here a BCardLayout
    archive with that field as a BPoint and "BLayout:items" -1): GetObject() and three other
    methods call debugger() ("BUnarchiver used with legacy or unprepared archive."), and BLayout's
    and BViewLayoutItem's archive constructors use them for every archive. Seed 73, reported as a
    hang (the "debug task" thread waits for the crash dialog). Main stops the same way. Fix: branch
    unarchiver-legacy-archive (ad151c0850): B_BAD_DATA / false / nothing without a manager.
    archtest 32, 33.
Found by campaign 5 (2026-12-13; first run on libfix23, restarted on libfix24, libfix25 and libfix26):
33. BBitmap::_InitObject(): size = bytesPerRow * rows in int32, and only a too small row length is
    refused: a large one wraps the size around (bitmap smaller than its rows). Archives with
    _rowbytes 2^31 - 1 (seed 91: crash reading the bits) and ~10^9 (seed 92: crash clearing the
    bits at 0x68020000, in the server memory reservation). The app_server refuses such bitmaps since
    #948 (merged 2026-12-09, after the laptop's 2026-12-08 nightly), but B_BITMAP_NO_SERVER_LINK
    bitmaps are allocated in the client from the wrapped size. Crashes main too. Fix: branch
    bitmap-row-size (0cffc7e45c): B_BAD_VALUE above INT_MAX, as the app_server. archtest 34, 35.
    Seed 94 (libfix24 run, crash in the harness reading the bits) is the same bug: clean on libfix25.
34. BDragger::_DetermineRelationship(): with no target, it took Parent() or ChildAt(0) for the
    archived relation (_rel), NULL included, and for a parent relation asked the NULL parent for
    its bounds. A dragger archive with _rel 2 (TARGET_IS_PARENT) added to a window directly crashed
    in AttachedToWindow() (seeds 93, 95). Crashes main too. Fix: branch dragger-archive-relation
    (6c2779269e): B_ERROR without the parent or child, as for an unknown relation. archtest 36.
35. BColorControl: any archived cell size taken; it sets the control's size, and each ramp is drawn
    with one line per pixel of width. _csize 786432 (seed 96): on main a crash in BView::AddLine()
    from _DrawColorRamp(), with the fixes a hang drawing a 25-million-pixel ramp. Fix: third commit
    on colorcontrol-archive-layout (1d52a2aa6f): archived sizes outside (0, 256] become 8.
    archtest 37.
36. Review, not fuzzed: BColorControl found its "_red", "_green" and "_blue" text fields with
    FindView(), which also searches the children's children: a color control holding another one
    used, or removed and deleted, the inner one's fields. Same mistake as the menu bar lookup in
    menufield-archive-menu and the text view lookup in textcontrol-archive-text. Fix: first commit
    on colorcontrol-archive-layout rewritten (4f0ba223f8): own children only. archtest 38.
37. Control layout items (BTextControl, BMenuField, BAbstractSpinner: label and text view / menu
    bar items) from an archive learn their control only in the control's AllUnarchived(); an
    archive holding the items without the control leaves them with a NULL control, and IsVisible(),
    SetFrame(), BaseMinSize(), FrameInParent() used it. Finding 9 said a lone item does not reach a
    shelf; through a layout it does: a BCardView whose card layout held a spinner label item
    (seeds 91, 92 of the libfix25 run; crash in BAbstractSpinner::_ValidateLayoutData() from
    BCardLayout::_ValidateMinMax()). Crashes main too. Fix: branch layout-items-without-control
    (008c9aa941): without a control the items are hidden and take no space. archtest 40-42.
38. Code reading, not fuzzed: BAbstractSpinner::TextViewLayoutItem::Instantiate() made a
    LabelLayoutItem, so the spinner's AllUnarchived() failed with B_BAD_TYPE and so did the whole
    archive, for real archives of a spinner laid out through its items. Fix: branch
    spinner-textview-item (1a9374fcae). archtest 39.
39. BLayout::AllUnarchived(): a view item naming the layout's own view (seed 92 of the libfix25
    run: a BCardView's first item named token 0, the card view) made sizing recurse until the
    stack ran out (SIGSEGV with no handler output: the kernel could not push the signal frame;
    found after giving the harness a sigaltstack). Crashes main too. Fix: third commit on
    layout-archive-items (89c8810a4d): B_BAD_DATA for a view item naming the owner view or a view
    above it. archtest 43.
40. Code reading, with 38: a deep archive of a spinner held its private children (text view,
    buttons) that have no Instantiate(), so every spinner archive failed to unarchive. Fix: second
    commit on spinner-textview-item (876830fdc7): archive the spinner without children (the
    archive constructor makes them). Seen, not fixed: the archive constructor never reads _align,
    _button_style, _divider (FindInt32(name) value compared with B_OK).
Found by campaign 5 on libfix28 (all 21 branches; seeds 91-98 x 100k, guarded 101-102 x 20k):
41. BSlider (finding 22 again): one hash mark per pixel is no limit when the frame comes from the
    archive too: seed 98, a slider 1.6e9 pixels wide with 1.5e9 marks, overflowed the line count
    again ("Calling BeginLineArray with a count <= 0"). Fix: slider-hashmark-count amended
    (1585c1d686): also at most 65536 marks. archtest 44 (fails on main and libfix28, passes on
    libfix29 = libfix28 + the amended commit).
    Not bugs: guarded 101 and 102 stopped in the guarded heap's debugger() "failed to create area
    for allocation of 25165825 pages": BMessage::Unflatten() of a nested message (BListView,
    BControl archive constructors) with field_count ~2^32 asks for field_count * 24 bytes (96 GiB);
    plain malloc returns NULL and Unflatten() returns B_NO_MEMORY (SSIZE_MAX checked for 32-bit).
    Only the guarded heap stops on a failed allocation, so guarded runs end at the first such input.
    Seed 92 "HANG" at iteration 97727 does not replay (c10/92 clean in under 2 s); cause not found.
    Seed 95 reported a hang after its last iteration, as in the libfix26 run: the harness's exit
    path, not investigated. Seed 98 and the guarded runs were killed by the debug_server "kill"
    action (fuzzarch has no handler for debugger() calls; the run log shows only "Kill Thread"),
    in the first run and the rerun alike; replays went through a copy, fuzzrep, whose action is
    "report" (a report file on the Desktop, no alert).

Campaign 5 on libfix29 (libfix28 + the amended slider commit; seeds 98, 99, 100, 111 x 100k, guarded
103-104 x 20k): seeds 98-100 clean (98 now runs through). Seed 111 (iteration 31724) and guarded 103
(iteration 0) and 104 (iteration 2425) were stopped by the watchdog in LinkReceiver::ReadFromPort(),
waiting for the app_server, from font, view and window calls, while my exit-hang rerun of seed 98
was drawing on the same desktop (it took 360 s instead of 38 s); c12/111 and c12/104 replay clean.
The 97 saved inputs (found*, c2-c11) replay clean on libfix29; archtest 1-44 pass.
Exit "hangs" (seed 95 twice, seed 98 once): rerun without the watchdog, Debugger --save-report 15 s
after the summary showed only the main thread left, and the team's server_memory area at 1.7 GB
(archived bitmaps up to 2 GB are allowed); killed then, so whether it would have ended is not known; not
pursued.

Campaign 5 on libfix29, second run (seeds 121-128 x 100k, guarded 131-132 x 20k; nothing else running):
42. SimpleLayouter::_CalculateSumWeight(): archived layout weights unchecked (group/split item,
    grid row/column). One NaN weight makes the scale NaN and every scaled weight INT64_MIN: an even
    count sums to 0 (on 32-bit the long return is 0 for any count) and _LayoutStandard() divides by
    it (SIGFPE). Seed 127 at iteration 59284: a BGroupView with item weights 1 and NaN. Crashes main
    too. Fix: branch layouter-weight-sum (76a44c4d43): negative, infinite and NaN weights count as 0
    (ComplexLayouter::SetWeight() already clamps negative ones), equal weights whenever the integer
    sum is 0. archtest 45-47.
    Seeds 122 and 123: hang after the last iteration again (exit path, see above).
    Seed 131 (guarded): the 96 GiB field_count allocation again (BUnarchiveManager constructor).
    Seed 132 (guarded): clean.
Campaign 5 on libfix30 (libfix29 + layouter-weight-sum = all 22 branches; seeds 127, 141-147 x 100k,
guarded 151-152 x 20k): seed 127 now clean; 141 hang after its last iteration (exit path);
142, 144-147, guarded 151 and 152 clean; seed 143:
43. FIXED on a branch (crashes main too): a tab's view with two owners. BTabView::AllUnarchived()
    (token 0, runs first) gives each tab its view (AssumeOwnership); a view token that nothing
    adopted (here token 1, a plain BView with "_views" = the first tab's view) then takes the same
    view as its child in its own AllUnarchived(): the view still has no parent, because
    Select(fSelection) returns at once when the archived "_sel" equals fSelection (the selected
    view is never added to the container there). A later AllUnarchived() fails (the string view's
    layout token names a BView: B_BAD_TYPE), the cleanup deletes the unadopted view and its
    children, and the tab keeps the freed view: double free in ~BTab() from ~BTabView() (guarded
    heap: SIGILL archiving the tab view). Input c14/143.bin.
    Not a missing check: in a real archive the selected tab's view is claimed twice by design (the
    tab adopts it, then the archived container adds it as its child; ~BTab() removes it first).
    So "one owner per object" in the manager would break real tab views. A fix needs the
    manager's adoption state in BView::AllUnarchived() (refuse a child another object owns unless
    it is already this view's child) plus BTabView adding the selected view (or, with a card
    layout, all views) to its container at once; to be done and tested against real tab view
    archives with and without layout (archtest 12, 17-20, 23, 24) before it can be a PR.
    FIXED 2026-12-13 on branch tabview-view-owner (on top of tabview-archive-container and
    view-unarchive-layout): BView::AllUnarchived() refuses a child another object owns unless
    it is already its child (new private BPrivate::Archiving::IsOwned()), BTabView::AllUnarchived()
    adds the views the container holds at once; plus the sibling found on the way:
    AssumeOwnership()/RelinquishOwnership() did nothing for an object whose own AllUnarchived()
    had run (token cleared), so a tab's view placed before the tab view was deleted on failure
    and freed again by the tab. archtest 48/49 (this input's shape, selected / other tab) and
    50 (view before the tab view): main and libfix30 crash or "double free", libfix31 PASS.
Campaign 5k on libfix30 (seeds 161-168 x 100k, guarded 171-172 x 20k, 2026-12-13 14:10-14:15):
nothing new. 161-167 and guarded 172 clean; 168 hang after its last iteration (exit path, replays
clean); guarded 171 stopped by the guarded heap refusing a huge allocation in BMessage::Unflatten()
(nested message of a BListView archive, the known field_count case), replays clean on the plain
heap. Inputs c15/168.bin, c15/171.bin.
Campaign 5l on libfix30 (seeds 181-200 x 100k, guarded 201-204 x 20k, 2026-12-13 14:23-14:37,
partly while libfix31 built on the same laptop): 181, 182, 184, 190-192, 194-200, guarded 201 and
203 clean; 187-189, 193 hang after their last iteration (exit path); 183, 186 watchdog stops that
replay clean (load); guarded 202 the 96 GiB refusal; seed 185 and guarded 204:
44. BMenu archive constructor: any "_layout" value, and for a matrix menu an item without a
    frame in "_i_frames" was added with AddItem(BMenuItem*), which calls debugger() for matrix
    menus (input c16/185.bin, on libfix30/31). An object of "_items" that is not a BMenuItem was
    leaked (still is: see 46). Branch menu-archive-layout: three layouts only, unplaceable items
    deleted.
    archtest 51.
45. BMenuItem without a label (archive without "_label", or whose submenu has no name; also
    BMenuItem(NULL, ...)): DrawContent() called strlen(NULL) when truncating (input c16/204.bin:
    menu bar frame from -inf, width NaN), SetTrigger() strchr(NULL) ("_user_trig").
    Branch menuitem-no-label. archtest 52, 53.
Campaign 6 on libfix32 (all 25 branches; seeds 211-230 x 100k, guarded 231-234 x 20k, 2026-12-13
evening): 211-214, 216, 217, 219-226, 228, guarded 231, 233 clean; 211, 213, 219, 220, 228 hang
after their last iteration (exit path); 215, 218, 227, 230 watchdog stops that replay clean;
guarded 234 the 96 GiB refusal. Seed 229 and guarded 232:
46. BTextToolTip archive constructor empty: no BToolTip(archive), fTextView left uninitialized;
    View()/Text()/SetText() and the destructor use it. Found because menu-archive-layout then
    deleted "_items" objects that are not BMenuItems (input c17/229.bin: a BTextToolTip there,
    crash in ~BTextToolTip()). That delete is taken out of menu-archive-layout (still leaked as on
    main: other classes may have the same kind of constructor). Branch texttooltip-archive.
    archtest 54.
47. BUnicodeChar::FromUTF8() used U8_NEXT_UNSAFE: a string ending inside a character (lead byte,
    then the null) read past the null, and callers looping to 0 went on (input c17/232.bin: menu
    item label "\xff\xfe\xc0\x80\xe2\x82", guarded heap stop in BMenu::_CalcTriggers() on attach).
    Branch unicodechar-bounded-utf8: U8_NEXT over at most 4 bytes up to the null, invalid gives
    U+FFFD. archtest 55 (guarded).
libfix33 (all 27 branches, menu-archive-layout amended): archtest 1-55 58 of 58 PASS, 115 inputs
replay clean; VM 109 fix33 gcc2 + x86 116 of 116 PASS.
Campaign 7 on libfix33 (all 27 branches; seeds 241-260 x 100k, guarded 261-264 x 20k, 2026-12-13
15:45-16:00): nothing new. 241, 245 hang after their last iteration (exit path); 243, 253 watchdog
stops that replay clean; guarded 262 and 264 the 96 GiB refusal (plain replay clean); the rest
clean. Inputs c18/.

Laptop KDL 2026-12-13 ~11:23, not a libbe bug: ASSERT page->Cache() == this (VMCache.h:358) in
vm_soft_fault(), in debug_server's "Crashed program" alert thread, under swap (about 140 crash alerts
of archtest/fuzzarch on main had piled up, plus the campaign). Known kernel race #1138 (fix: open
PR #1144, not ours). Since then ~/config/settings/system/debug_server/settings on the laptop kills
archtest, archtest-x86 and fuzzarch without an alert (removed when the laptop is released). Hangs
at seeds 94, 95, 96 of the libfix27 run (11:00-11:20) were swap stalls: none replays (libfix27,
libfix28). The harness now has a sigaltstack, so stack overflows report a backtrace.
Harness artifact, not a libbe bug: ui_color() crashes at 0x60008504 (seeds 15, 55, 58, 71, 72, 76,
78; never on replay). A fuzzed control whose message is B_QUIT_REQUESTED, aimed at the application,
made the harness's BApplication quit; ~BApplication() deleted the app_server's read-only memory
(mapped at 0x60000000) while the fuzz thread ran on (found with a delete_area() wrapper preloaded:
libdawatch, stack ServerMemoryAllocator::~ServerMemoryAllocator() <- ~BApplication() <- main). Any
team can ask a shelf's host to quit, so not a finding. Fixed in the harness (FuzzApplication: only
the fuzz thread ends it; and a check after each input that the read-only memory is still there);
seeds 71, 72, 76, 78 then run to the end.
Side note, not fixed here: BApplication::_ConnectToServer() calls ServerMemoryAllocator::AddArea(
sharedReadOnlyArea, area, base, true): since 8c5a0accf5 (2011) added the size parameter, "true" is
the size and readOnly is false, so the "read-only" memory is cloned writable at the 0x60000000
reservation. ui_color() now writes unset colors into it, so making it read-only needs ui_color()
changed too. Haiku master has the same call.
Not reproducible on replay (libfix16 and later; 15 is the harness artifact above): seed 15 (crash in ui_color() from BMenu::_InitData(),
address 0x60008508, a BMenuBar archive) and seed 17 (crash in the harness's own std::map, a
BSeparatorItem archive). Both inputs replay clean alone, so the damage likely came from an earlier
iteration of the same process; kept as fuzzarch-current-15/17 in the campaign folder.

Root cause behind 12, 13, 16, 17, 20, 21, 26, 30: on an error the manager skips AllUnarchived() for all (ctor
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
Haiku master has the same code for 24-29 too (checked 2026-12-13: Archivable.h FindObject/GetObject,
Menu.cpp static_casts, MenuField/TextControl/TabView archive constructors, TabView AllUnarchived,
GridLayout ItemUnarchived).
