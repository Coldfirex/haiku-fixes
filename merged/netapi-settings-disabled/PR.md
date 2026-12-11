Title: libnetapi: honour "disabled" for network services
Branch: netapi-settings-disabled

BNetworkServiceSettings(const BMessage&) never read the "disabled" field, so IsEnabled() was always true and net_server (Services.cpp) started a service even with "disabled true" in /boot/system/settings/network/services. GetMessage() already writes the field, so a disabled service also could not survive a load and save.

Two small fixes in the same file:
- kInterfaceNetworkTemplate had no {0, NULL, NULL} terminator, so DriverSettingsMessageAdapter walked past the end of the array when looking up a parameter in an interface's "network" block.
- A saved wireless network's MAC was formatted with "%2x", writing " a" instead of "0a".

Adds NetworkServiceSettingsTest (src/tests/kits/net).

## Revert plan

Revert 5713a2ba61. Nothing depends on it; net_server starts disabled services again.

## How this was tested

New `NetworkServiceSettingsTest` (a service with and without "disabled", and a disabled one after GetMessage() and reload). Built libbnetapi.so from main and from main with all seven libnetapi branches applied (each test checks only its own change), the same way for both, and chose it per run with LIBRARY_PATH; nothing was installed. Systems: x86_64 VM (gcc 15) and x86_gcc2 VM (test and library built with gcc 2.95.3, and again for the x86 secondary architecture with gcc 15).

| Build | main | this change |
|---|---|---|
| x86_64 | 2 failures ("disabled true" ignored, also after save and load) | pass |
| x86_gcc2, gcc2 | 2 failures | pass |
| x86_gcc2, x86 | 2 failures | pass |

## Known limits

The template terminator and the MAC format are not covered by the test: the first needs a settings file with an unknown parameter in an interface's "network" block and a guarded heap to show anything, the second sits in a private method that only runs when the system's network settings are saved. Both are one-line fixes checked by reading.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
