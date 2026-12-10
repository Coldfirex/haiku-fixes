# StyledEdit: close the Find and Replace windows with their document

Closing a document while its Find or Replace window is open leaves that window behind. The window keeps a plain pointer to the deleted document. The next search or replacement from it posts through that pointer into freed memory.

**Reproduce:**
1. Open two documents.
2. Open Find in the first one.
3. Close the first document.
4. Press Find.

With the guarded heap (`LD_PRELOAD=libroot_debug.so MALLOC_DEBUG=g`), StyledEdit stops in the debugger with an access to an address that "is not allocated" (size 848, the freed window). Without the guarded heap, the result depends on what reused the memory. `QuitRequested()` of the Find/Replace window uses the same pointer.

**Fix:**
- The Find and Replace windows send to their document through a `BMessenger` instead of `fHandler->Looper()->PostMessage()`. A message to a closed document now just fails.
- `StyledEditWindow::Quit()` asks its Find and Replace windows to quit. It uses messengers kept when they were created, because they may already be gone.

## Revert plan

Revert this commit. No other change depends on it, and no file formats or settings are involved.

## How this was tested

All runs were on an x86_64 VM. Stock `main` was compared with this branch, both built from the same tree, using the scripts attached in the hf folder (`stfix.sh`, `stfunc.sh`, `stsend.cpp`).

| Test | main | this branch |
|---|---|---|
| Guarded heap, Find on a.txt, close a.txt, press Find | stops in debugger (1 crash) | no crash |
| Find window of b.txt after a.txt closed: two finds + cuts on "foo foo b", saved | "  b" | "  b" |
| Replace all in all windows, saved | "bar a", "bar b" | "bar a", "bar b" |

Upstream Haiku (master 91410713bc) has the same code; FindWindow.cpp was last changed in 2013.

Assisted-by: Claude Opus 5.5
