DriveSetup: make the partition dialogs work from the keyboard

On a first install the mouse or trackpad does not always work, and DriveSetup is where the install disk gets partitioned. Most of it already works from the keyboard (Alt+Esc opens the menu bar, Alt+C/D/M/U, arrow keys in the list, Tab and Space in the alerts), but the Create, Format, Change parameters and Resize dialogs had four problems:

- They opened with nothing focused, so typing did nothing until Tab was pressed. Create and Resize now start in the size field, Format and Change parameters in the name field, with the text selected.
- Escape while a pop-up menu in the dialog was open (partition type, block size) cancelled the whole dialog, not just the menu. The dialog's Escape filter saw the key before the menu, whose menu bar holds the focus while it tracks; it now leaves keys aimed at a menu alone.
- An arrow key on the Create size slider threw it to the other end: the key step overflowed int32 (1 MiB times the steps per granule). One key press now moves 1% of the space, and the Resize slider does the same instead of 1 MiB per press. Exact sizes are typed into the size field.
- After an arrow key the "Partition size" label showed the previous size, because SizeSlider::SetValue() updated the size after BSlider::SetValue() had redrawn the label. The size is now computed first.

The size field in Create also gets the label "Size in MiB:", as in Resize; the unit was not shown anywhere.

Haiku has the same code (Haiku ticket #17231: DriveSetup cannot be fully used without a mouse).

Not changed here, found during the same test: from a fresh start, the first Down key in the disk list selects the second row (BColumnListView, shared with other apps), and the list loses its selection after a partition is created.

## Revert plan

Revert the two commits; they touch only src/apps/drivesetup and change no file format, settings or ABI.

## How this was tested

Keyboard only (keys sent through the QEMU monitor, screens read back with screendump), DriveSetup run from /tmp, partitioning only the 4 GiB scratch disk of each VM, VM snapshot before and rollback after.

- Before, stock DriveSetup on x86_64 nightly hrev60072+3365 (built 2026-12-19): Create opened with no focus; three Left keys took the slider from 4095 to 0 MiB while the label still said 4.00 GiB; Escape in the open partition type menu closed the Create dialog.
- After, x86_64 (hrev60072+3365, built with gcc 15 on the same build, 0 warnings): Initialize GUID Partition Map, Create (size field focused and selected, 1024 + one Right = 1065 MiB with matching label, Escape in the type menu closes only the menu, Escape again cancels), Create 1024 MiB, Format BFS (name focused), Resize 1065 to 1125 MiB with two Right keys (size field focused), Change parameters (name focused). checkfs of the resized volume: 0 not allocated, 0 already set, 0 could be freed, exit 0.
- After, 32-bit x86 (nightly hrev60072+3092, built 2026-12-17, gcc 2.95.3, no new warnings): the same steps except Resize, which that build's disk device manager does not offer (menu item disabled with and without the change). checkfs exit 0, 0/0/0.
- Starting DriveSetup from the Installer's "Set up partitions..." button by keyboard works, and DriveSetup gets the focus.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
