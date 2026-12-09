# ShowImage audit (2026-12-08, after showimage-large-images)

Read: ImageCache, ShowImageWindow (load handler, save/save panel, status, quit), ShowImageView (SetImage, image
operations, selection copy/drag, resize, save), Filter (FilterThread/ImageProcessor/Scaler threading), SelectionBox,
ShowImageApp (pulse, quit), ImageFileNavigator (folder navigation, trash).

Fixed (each its own branch from upstream/main, pushed to the fork, PR-LINK.txt ready, not opened):
- submitted/showimage-cache-race (PR 1118): use-after-free of a freshly loaded cache entry (purged by another loader thread between
  _RetrieveImage() and _NotifyListeners()). Reproduced on main with a widened window + guarded heap.
- submitted/showimage-mimetype-leak (PR 1119): new BMimeType per image shown, never deleted (also uninitialized before the first image);
  print settings not deleted with the window.

Checked, not bugs:
- fDisplayBitmap NULL after rotate/resize: Draw() falls back to fBitmap.
- Save panel: deleted on B_CANCEL, which BFilePanel also sends after saving.
- ImageProcessor::CopyPixel int32 offsets: max bpr*height <= INT_MAX/4*4 for ShowImage bitmaps.
- Filter::Start(false)/Wait(): each FilterThread releases the semaphore once; window thread waits for all.
- Window quit during a long rotation: works (tested on the 657 Mpx picture).

Noted, minor (not fixed):
- ResizeImage()/rotate do not recompose the checkerboard for B_RGBA32 (transparent images look different after).
- SaveToFile() ignores the translator the user picked (Translate(..., NULL, ...) picks any for the type).
- FolderNavigator::FindNextImage(): current file missing from the list -> BinarySearchIndex -1 -> "next" restarts
  at the first image.
- A window that quits before handling kMsgImageCacheImageLoaded keeps the bitmap reference taken for it (leak).
- Unreproduced crash while the user rotated and the test script quit/relaunched (submitted/showimage-large-images/
  crash-rotate-unrelated.report). The cache race above is a plausible cause (window drawing/rotating a freed bitmap).

Separate: app_server 16-bit scaler index (hf TODO).
