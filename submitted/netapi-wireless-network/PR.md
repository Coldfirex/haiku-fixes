Title: libnetapi: fix wireless_network flags and SSID copies
Branch: netapi-wireless-network

Three small bugs in BNetworkDevice's 802.11 helpers, found in a read-through of libnetapi:

- **Flags.** For an associated station, `fill_wireless_network()` ORed the encryption flag into `network.flags` instead of setting it, so `GetNetwork()` returned whatever flags the caller's struct already held. The scan-result variant already assigned it.
- **Name lookup without an SSID.** `get_station()` compared the station's SSID with the wanted name even when the station had no SSID element, using an uninitialised buffer. A lookup by name could match leftover stack contents, or read past the buffer.
- **SSID copies.** SSIDs were copied with `strlcpy()` from the raw element data, which is not NUL-terminated. `strlcpy()` keeps reading until it finds a NUL: past the SSID and, at the end of the driver's reply, past the buffer. A new `copy_ssid()` copies exactly the SSID's length, cut to fit the name.

Haiku master has the same code.

## Revert plan

Revert be43269. Nothing depends on it.

## How this was tested

A test program against libbnetapi.so built from main and from this branch, the same way for both, chosen with LIBRARY_PATH; nothing was installed. It ran under the guarded heap (`MALLOC_DEBUG=g`). A small preloaded library answered libbnetapi's 802.11 requests with crafted replies:

| Case | main | this change |
|---|---|---|
| Station without privacy, caller's `flags` set to all ones | flags `0xffffffff` | flags `0` |
| Station with no SSID, looked up by name "Ghost", with "Ghost" left on the stack at 8 different offsets | matched the station at 1 of 8 offsets | no match |
| Station with a 32-byte SSID | guarded heap stops the team: `strlcpy()` reads off the end of the 64 KB reply buffer | name is the first 31 characters |
| Scan result with a 32-byte SSID | the same, in `GetNetworks()` | name is the first 31 characters |

The results are the same on x86_64 (gcc 15) and on x86_gcc2, with both gcc 2.95.3 and the x86 secondary architecture (gcc 15). Exported symbols are unchanged.

On a laptop with an Intel AX200 (`iaxwifi200`), associated with a WPA2 network, read-only queries gave the same results with both libraries: the 9 cached scan results, and the associated network found by address and by name. No scan or join was done.

## Known limits

- `wireless_network::name` is `char[32]` in the public header, so a 32-byte SSID still loses its last character. Fixing that needs an API change.
- The information-element loops still trust each element's length byte; the data comes from the kernel driver.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
