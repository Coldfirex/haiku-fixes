# StyledEdit, Expander, CodyCam audit (2026-12-10, RenkuOS main 0979bbbbbc)

Read in full: all three apps. Tests on VM 108 (x86_64): appaud.sh (run 1, results-run1.txt; window index and
FTP port wrong there), appaud2.sh (run 2, results-run2.txt), ctlwin.cpp (ctlwin-results.txt).
Tools: ccupload.cpp (CodyCam upload clients outside CodyCam), ftpfake.py, stsend.cpp, ../mediaconverter-audit/mccpu.cpp.
DRAFT - write-up and fixes in progress.

## Confirmed by test
StyledEdit
- Find/Replace window outlives its document: Find after closing the document -> use-after-free (guarded heap:
  "tried accessing address ... which is not allocated"). Quit() never closes fFindWindow/fReplaceWindow; they keep
  fHandler = the deleted window.
- StyledEditView::_UpdateStatus() leaks a BMessage on every insert/delete/selection change (SendMessage copies):
  50000 selections +17 MB (~350 B each).
Expander
- .gz rule: file name with $(...) runs a command ('x$(touch PWNED).gz' created PWNED): the %s path is escaped for
  double quotes, but inside backticks \$ becomes $ again. .gz/.bz2 expand next to the source, not into the
  destination. BOTH FIXED UPSTREAM: haiku bf3938dd4a (2026-09-28, #19935 #7800) - import.
- Settings file: name length read without a bound before Read() into char[B_FILE_NAME_LENGTH] -> stack overflow
  (crafted settings: general protection fault at start).
- Reads at most 50 output lines / 100 ms: a 20000-file zip takes 42.6 s vs 11.2 s for unzip alone.
CodyCam
- Settings window (user report): fixed 600x400, no layout, resizing does not help (mixer web: 595 px visible, 5263
  px to scroll). Fix on branch codycam-settings-window: layout + fit to controls (max 90% of screen).
- FTP connects to port 5376, not 21: BNetAddress::SetTo(host, "tcp", "ftp") passes the network-order s_port to
  SetTo(host, port), which htons() it again (libnetapi; same upstream). FTP upload cannot work at all.
- SftpClient::Connect: `if (host.FindFirst(':'))` is true for -1 -> MoveInto(port, -1, ...) empties the host:
  "example.com" -> "sftp login@" (only "host:port" works).
- ~SpawningUploadClient: kill(-1, SIGTERM/SIGKILL) when the spawn never happened (fCommandPid -1): kills CodyCam
  itself on Haiku (kill(-1) = own team), every process with a POSIX kill(-1). SpawnCommand returns B_ERROR as bool
  (true) when no pty.
- FtpClient: a server that closes during a multi-line reply -> endless loop (_GetReplyLine returns true with an
  empty line at EOF), output grows without bound (74 M lines in 20 s).

## Not reproduced / not a bug
- StyledEdit "Replace all in all windows": the forwarded message has no "allwindows" and `bool allWindows` is read
  uninitialized; was false in the test (no loop). Still undefined behaviour - fix with the Find window change.
- Expander .gz with spaces in the path: works (bash does not split the backtick result in a redirection).

## From reading (not tested)
- CodyCam VideoConsumer::FtpSave: ctime((const time_t*)&uint32) reads 8 bytes from a 4-byte variable on 64-bit.
- CodyCam FTPINFO is printf: the password is printed to stdout at start and on every change.
- CodyCam active FTP: PORT with the address of a socket bound to INADDR_ANY (0,0,0,0). PASV address from the
  server is used as is (no check against the control connection).
- CodyCam VideoConsumer: fFtpBitmap leaked on FormatChanged; DeleteBuffers() dereferences NULL fBitmap[j] after a
  partial CreateBuffers(); Disconnected() deletes fFtpBitmap without clearing it.
- Expander: stale 'exit' of a stopped thread is taken for the next expansion/listing; chdir() result unchecked;
  GenericThread::~GenericThread kill_thread()s itself before delete_sem; zombie per expansion (no wait);
  MatchingRule() uses an uninitialized MIME type when the file has none; ExpanderThread leaks argv and the data
  store copy; ThreadStartup on posix_openpt failure leaves stdout/stderr redirected.
- StyledEdit: "Save as" after a cancelled save-on-close keeps SAVE_THEN_QUIT in the panel (closes the window);
  statistics count bytes as characters; palette "dark gray" alpha 0x83 (never marked); uncascade uses left for top;
  Print() loops forever on a line taller than the page; OpenDocument() reads another window's fSaveMessage
  unlocked; Unlock opens the read-only file for writing.
