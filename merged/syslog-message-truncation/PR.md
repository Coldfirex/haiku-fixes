# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: libroot: fix syslog truncation stack overflow

Target: RenkuOS/Source `main`. One commit, `src/system/libroot/posix/syslog.cpp`.

vsnprintf() returns the length that would have been written. When the
message did not fit, send_syslog_message() used that length as an index:
the else branch wrote a newline past the end of the 2048-byte stack
buffer, and a slightly too long message sent bytes vsnprintf() never
wrote.

Clamp the length to what was actually written (and to 0 on an encoding
error). The newline then always fits, overwriting at most the
terminating null, so the out-of-range branch goes away.

## How this was tested

Proxmox/QEMU VM, x86_64. libroot.so built with and without this change from
the same tree (only send_syslog_message() differs), loaded per process with
LIBRARY_PATH. One syslog() call per run, message lengths 1990 to 4096:

- Up to 1991 characters: both versions log the message intact.
- 1992 characters and longer: unpatched logs 4 bytes of stack data after the
  text; patched truncates cleanly to 1991 characters.

The out-of-range newline write in the old code did not crash in these runs.
