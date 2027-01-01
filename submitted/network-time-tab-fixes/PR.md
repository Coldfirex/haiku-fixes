## Summary

Fixes for the Network time tab of the Time preferences, and for `Time --update`. They are in one pull request because they are small, and all in the same two source files. Each is its own commit.

- **Fraction of a second (32-bit):**
  - **Cause:** the computation of the microseconds of the server time overflowed with a 32-bit `long`, so the fraction was lost, and the clock was set up to a second too early or half a second too late.
  - **Change:** it uses 64 bits.
- **Revert without a settings file:**
  - **Cause:** there were no old settings to go back to. Revert emptied the server list, switched off "Try all servers", and an empty settings file was saved on quit.
  - **Change:** Revert goes back to the defaults. It is also only enabled when something has changed.
- **Removing the last server:**
  - **Cause:** this could store -1 as the default server, and adding a new server didn't change it. Without "Try all servers", synchronizing then failed until a server was selected.
  - **Change:** the default server is never below 0, and an old -1 is read as 0.
- **Stop:**
  - **Cause:** the thread was killed, which leaked its socket and could leave a lock of the heap behind. It also read the server list while the window could change it.
  - **Change:** the thread has its own list and finishes by itself, without setting the clock or showing a result.
- **Error texts:** an empty server list shows "No time server is selected" instead of "(null)", a timeout is shown as a timeout, a short answer no longer shows an old error (by reading, not reproduced), and the error code of an earlier server is no longer shown with the message of a later one.

## Revert plan

Revert the three commits, the last one first. Nothing else depends on them, and the format of the settings file is unchanged.

## How this was tested

Time built from `main` (a9d43d758f) without and with these changes, on hrev60072+4859 (built 2026-12-29) in QEMU, x86_64 and x86_gcc2h, with a small time server on 127.0.0.1 and messages sent to the application. Both were compiled by hand, not with jam, and with empty ICU headers, as Time includes but doesn't use them. x86_gcc2h used `g++-x86`. Except where noted, the results are the same on both architectures.

| | Before | With this change |
|---|---|---|
| Server time ends in .75 s, clock minus full second (x86_gcc2h) | +0.14 s | +0.82 s |
| The same (x86_64) | +0.79 s | +0.82 s |
| No settings file, Revert | 0 servers, "Try all servers" off | 3 servers, on |
| Then quit | empty settings file | defaults saved |
| All servers removed, one added, "Try all servers" off, synchronize | default server -1, clock not set | default server 0, clock set |
| Empty server list, synchronize | "(null)" | "No time server is selected" |
| No answer | "Waiting for answer failed" | "Waiting for answer failed: Operation timed out" |
| Synchronize and Stop, 20 times | 20 open sockets stay | none stay |

- **Also checked with this change:** an answer that arrives after Stop doesn't change the clock. Stop and synchronize again shows the result of the second run only. With a silent first server and "Try all servers", the second one is used. Revert brings back a removed server. Changing the list 15 times during a run causes no crash.
- **Real servers:** `Time --update` with the default servers works (x86_64). This was with an earlier version; after it, only the short answer, two values for missing settings and a comment were changed, and all other tests were run again.

## Known limits

- After Stop, the old thread can go on for up to 3 seconds per request, and longer in a name lookup. It doesn't set the clock.
- #2611 also changes `ntp.cpp`, so there may be a small conflict. IPv6 servers and the exit code of `Time --update` are left to it.
- Not tested: arm64 and riscv64.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
