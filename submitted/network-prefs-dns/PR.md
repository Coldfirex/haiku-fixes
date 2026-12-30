# Network preferences: check, load and save DNS servers correctly

## Summary

The DNS settings accepted any text as a server, for example `1.1.1.1.` or `0.0.0.0`, and Apply saved it. Several other things went wrong in the same panel:

| | Before | With this change |
|---|---|---|
| Adding `1.1.1.1.`, `0.0.0.0`, `hello`, a duplicate | added and saved | refused with a message; a duplicate selects the existing entry |
| An IPv6 server in the file | shown as `0.0.0.0`, and Apply saved that | shown and saved as it is |
| No server in the file | two `0.0.0.0` entries, and Apply saved them | empty list |
| Servers entered by hand | replaced by net_server's own when it next wrote the file | kept |
| `options` lines, comments, further search domains | removed by Apply | kept |
| Revert | did nothing | restores the file from when the panel was opened; net_server then updates it if it wrote that file itself, or if the file has no servers |
| No servers left in the automatic mode | no message | a message |
| Saving fails | no message | a message, and the old file stays |

A new "Mode" menu, like the one for IPv4 and IPv6, selects who owns `resolv.conf`. In the automatic mode, net_server fills in the servers it learns from the network. In the static mode, it leaves the file alone; net_server already knows the `# Static DNS Only` line for this. When the automatic mode is applied, the panel asks net_server with a new message to fill in the servers at once.

The panel now reads the file itself. Before, it showed the resolver's view of it, which only has three servers and stores IPv6 addresses elsewhere. The new file is written under another name and then renamed. When Apply removes invalid servers from a static file, a message names them.

Haiku has the same code.

The change is over 400 lines because half of it is the new `ResolverFile` class: the panel can only keep options, comments and IPv6 servers if it reads and writes the whole file itself. Checking the servers without that would still save a damaged file.

## Things to know

- Files saved by the old panel show as automatic, because they carry the line that lets net_server replace the servers. To keep your own servers, choose Static and apply once. Applying the automatic mode instead removes them; the panel says so if no servers are left, and Revert brings them back.
- Comments and options are kept in the static mode only. In the automatic mode, net_server writes the whole file.
- #2395 makes running programs notice a changed `resolv.conf`. It is independent of this change. #2384, #2385, #2386 and #2441 also touch net_server. Each of the five merges with this branch without conflicts.

## Revert plan

Revert commits 72b804fc31 and 1ebb6897b6. A file saved in the static mode stays valid: net_server already understands it without this change.

## How this was tested

On hrev60072+4281 (built 2026-12-25) in QEMU, x86_64 and x86_gcc2h. The unfixed and the fixed code were built from this branch's source, without and with the change. The results were the same on both architectures.

- **The panel:** a test program opened the panel's add-on, pressed its buttons and compared the list and the file. It covered all rows of the table, plus moving and removing entries, an invalid domain, and removing the last server. Each fault in the table showed with the unfixed code and was gone with the fix.
- **With net_server:** the matching net_server ran with a DHCP server on a second network card. A server added by hand was gone after net_server was restarted with the unfixed code, and stayed with the fix. Switching to automatic brought the DHCP servers back at once, and Revert restored the static file.
- **net_server in trouble:** when it doesn't answer, Apply returns after 1.1 seconds, and net_server fills in the servers later. When it can't write the file, the panel shows the error and Revert is available.
- **Revert and the new messages (72b804fc31):** 1ebb6897b6 was compared with 72b804fc31, and the steps above were run again. With a file of the old panel, Static, Apply and Revert lost the servers before: the list was empty when net_server had learned no servers (x86_64), and had only the DHCP servers otherwise (x86_gcc2h). Now the file is the same as when the panel was opened, also after applying the automatic mode, and when net_server doesn't answer. A file of net_server with the servers of another network is updated on Revert. Both messages appeared on both architectures.
- **In the Network application (1ebb6897b6):** the add-on was loaded by the installed application, and the panel was compared on screen with the unfixed one.

The test program is not in the tree, as it needs a desktop and replaces the system's `resolv.conf`.

## Known limits

- The resolver uses only the first three servers. The panel keeps more, but doesn't say so.
- The list isn't updated while the panel is open and the network changes.
- If only net_server fails, the message still says that the settings could not be saved.
- Not tested: arm64 and riscv64.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

