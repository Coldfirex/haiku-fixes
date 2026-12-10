# CodyCam: stop reading an FTP reply when the server closes

`FtpClient::_GetReplyLine()` returned true when the connection had been closed, with an empty line. When that happened in the middle of a multi-line reply (RFC 959 §4.2), `_GetReply()` waited forever for the closing "nnn " line, printing the whole reply so far again for every empty line. A server that sent "220-Welcome" and closed the connection made CodyCam print 72 million lines in 20 seconds.

**Fix:**
- A line is reported only when it was complete.
- Each line of a reply is printed once.
- `line[3]` is no longer read on lines shorter than four characters. With libstdc++ assertions enabled, a "22" reply aborted CodyCam.
- `outCode` is no longer compared before it is set, when the first line already failed.

## Revert plan

Revert this commit. Nothing else depends on it; it changes only CodyCam's FTP upload.

## How this was tested

Tested on an x86_64 VM. Stock and fixed `FtpClient.cpp` were linked into a test program (`ccupload.cpp`) and run against a fake FTP server (`ftpfake.py`). The server listened on port 5376, the port stock libnetapi connects to for "ftp" (#1197).

| Server behaviour | main | this branch |
|---|---|---|
| "220-Welcome", then close | **endless loop**: 71.8 million output lines in 20 s, ended by the test's alarm | `Connect` fails at once |
| "22", then close | **abort()**: libstdc++ assertion "__pos <= size()" on `line[3]` | `Connect` fails at once |
| Normal multi-line greeting, then login, CWD | works | works |

Upstream Haiku (master 91410713bc) has the same code.

Assisted-by: Claude Opus 5.5
