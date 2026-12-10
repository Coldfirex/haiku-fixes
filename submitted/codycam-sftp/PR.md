# CodyCam: fix the SFTP host name and deleting an unused SFTP client

**SFTP host name dropped.** `SftpClient::Connect()` checked for a port with `if (host.FindFirst(':'))`. That is also true when there is no colon, because `FindFirst()` returns -1. The host was then moved into the port string from offset -1, which left the host empty. A server "example.com" became the command `sftp login@`, so only "host:port" worked. The fix tests for `>= 0`.

**Deleting an unused client killed CodyCam.** `~SpawningUploadClient()` sent SIGTERM and SIGKILL to `fCommandPid` even when no command had been started, and `fCommandPid` is -1 then. `kill(-1, …)` signals every process the caller may signal (POSIX `kill()`); on Haiku that is the caller's own team. Deleting such a client therefore killed CodyCam. The destructor now stops the command only if one was started, and closes the pty only if one was opened.

**Wrong return value.** `SpawnCommand()` returns `bool`, but returned `B_ERROR` when no pty could be had, and that is true as a `bool`. It now returns false.

## Revert plan

Revert this commit. The changes only affect CodyCam's SFTP upload.

## How this was tested

Tested on an x86_64 VM. Stock and fixed `SftpClient.cpp` and `SpawningUploadClient.cpp` were linked into a test program (`sftptest.cpp`). A fake `sftp` first in PATH printed its arguments, and each case ran in a child process.

| Test | main | this branch |
|---|---|---|
| Server "example.com" | command `sftp user@` | command `sftp user@example.com` |
| Server "example.com:2222" | `sftp -oPort=2222 user@example.com` | same |
| Delete a client that never connected | **process killed by SIGTERM** | process continues |

Upstream Haiku (master 91410713bc) has the same code.

Assisted-by: Claude Opus 5.5
