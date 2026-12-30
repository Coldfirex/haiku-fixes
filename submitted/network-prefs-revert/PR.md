## Summary

Problems in the FTP, Telnet, SSH and hostname panels of the Network preferences:

| | Before | With this change |
|---|---|---|
| Turning a service off and on again, or using Revert | its port, addresses and arguments are replaced by the default ones: an SSH server started with `-p 2222` no longer listens there | they are kept |
| Selecting another panel right after the click, or using Revert from another panel | the Enable/Disable button stays greyed out | the button can be used |
| The services file can't be written | no message | an alert with the reason |
| The `sshd` user can't be created | SSH is turned on without it | an alert, and SSH stays off |
| Hostnames like `my host`, `-host` or `a..b` | saved | refused with an explanation |
| Reverting a hostname | not possible | restores the name from when the panel was first opened |

- **Services:** turning a service off removed its entry from the settings. Now the entry is marked as `disabled`, which net_server already understands. The default values are only used if there is no usable entry.
- **Button:** it follows the saved setting instead of what net_server is running at that moment, so it no longer has to be disabled for half a second after a click.
- **Hostname:** letters, digits, and hyphens are allowed, in parts of up to 63 characters separated by dots, and 253 characters in total (RFC 952, RFC 1123 section 2.1, RFC 1035). Spaces around the name are removed.
- The Revert button is updated after it has been used, and the destructors of the four items are guarded against a view that was never created. Nothing deletes these items today, so that part is only a precaution.

`ServiceView` gets a new virtual method, and the add-ons derive from it or allocate it, so the application and these add-ons have to come from the same build. They are in the same package.

## Revert plan

Revert commit 2d8d5c3811. Nothing else depends on it. The format of the settings is unchanged: entries marked as `disabled` stay off with the old application, too.

## How this was tested

On hrev60072+4281 (built 2026-12-25) in QEMU, x86_64 and x86_gcc2h. A test program showed the real window with the four add-ons, built without and with this change, and worked with the running net_server. The results were the same on both architectures.

- **Services:** FTP with its own port and arguments was turned off and on, reverted, and reverted from another panel, and the services file was read after each step. Also with no entry, with a disabled entry, and with an entry without a command. SSH answered on port 2222 again after being turned off and on; without the change, the connection was refused.
- **Errors:** the services file and the hostname file were each replaced by a directory, and creating the `sshd` user was made to fail.
- **Hostname:** 11 invalid and 5 valid names, up to 300 characters, then Revert.
- **State in the list:** 40 clicks per build, half of them with the processors busy. The list always matched net_server 1.5 seconds later.
- **The application itself** started with the add-ons built from this branch.

## Known limits

- If a service is enabled but can't be started, for example because its port is taken, the list says "off" while the button says "Disable". The button used to stay at "Enable", and there is still no message about the reason.
- Turning on a service that had no entry and using Revert leaves a disabled entry in the file.
- Comments in the services file are lost when the application saves it, as before.
- Names with an underscore are refused, as the RFCs don't allow them. An existing one is kept until another name is applied.
- Revert in the IPv4 and IPv6 panels is not part of this.
- Not tested: arm64 and riscv64.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
