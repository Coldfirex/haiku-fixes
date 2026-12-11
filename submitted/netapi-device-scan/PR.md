Title: libnetapi: time out BNetworkDevice::Scan() waits
Branch: netapi-device-scan

Two problems in `BNetworkDevice::Scan()`:

- **`Scan(true)` could wait forever.** It waited for its listener looper to see the driver's "scan done" notification, with no time limit. If the notification never came, the caller hung; `ifconfig <device> scan` uses this. The wait now ends after 30 seconds, quits the listener and returns `B_TIMED_OUT`.
- **The listener leaked** when the first scan request failed and bringing the interface up failed as well: the early return left the looper and its port behind.

The non-waiting `Scan(false)` used by NetworkStatus and the Network preferences is unchanged.

Haiku master has the same code.

## Revert plan

Revert e5b05ab. Nothing depends on it.

## How this was tested

A test program (`nl2.cpp`, in the hf record) against libbnetapi.so built from main and from this branch, the same way for both, chosen with LIBRARY_PATH; nothing was installed. It ran under the guarded heap (`MALLOC_DEBUG=g`). A small preloaded library answered libbnetapi's 802.11 requests for a fake device:

| Case | main | this change |
|---|---|---|
| Scan request accepted, "scan done" never sent | still waiting when killed at 45 s | `B_TIMED_OUT` after 30.0 s, no ports left behind |
| Scan request fails, bringing the interface up fails | `B_IO_ERROR`, one port left behind | `B_IO_ERROR`, no ports left behind |

The results are the same on x86_64 (gcc 15) and on x86_gcc2, with both gcc 2.95.3 and the x86 secondary architecture (gcc 15). Exported symbols are unchanged.

## Known limits

- 30 seconds is a fixed limit. Scans normally finish within a few seconds; the limit only bounds a driver that never reports.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
