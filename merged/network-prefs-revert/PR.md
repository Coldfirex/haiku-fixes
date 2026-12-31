## Summary

Problems in the FTP, Telnet and SSH panels of the Network preferences:

| | Before | With this change |
|---|---|---|
| Turning a service off and on again, or using Revert | its port, addresses and arguments are replaced by the default ones: an SSH server started with `-p 2222` no longer listens there | they are kept |
| Selecting another panel right after the click, or using Revert from another panel | the Enable/Disable button stays greyed out | the button can be used |
| The services file can't be written | no message | an alert with the reason |
| The `sshd` user can't be created | SSH is turned on without it | an alert, and SSH stays off |

- **Services:** turning a service off removed its entry from the settings. Now the entry is marked as `disabled`, which net_server already understands. The default values are only used if there is no usable entry.
- **Button:** it follows the saved setting instead of what net_server is running at that moment, so it no longer has to be disabled for half a second after a click.
- The Revert button is updated after it has been used.
- **Second commit:** the destructors of the service and hostname items are guarded against a view that was never created. Nothing deletes these items today, so this is only a precaution.

`ServiceView` gets a new virtual method, and the add-ons derive from it or allocate it, so the application and these add-ons have to come from the same build. They are in the same package.

## Revert plan

Revert commits 6a1edf490b and b5c206c86a. Nothing else depends on it. The format of the settings is unchanged: entries marked as `disabled` stay off with the old application, too.

## How this was tested

On hrev60072+4281 (built 2026-12-25) in QEMU, x86_64 and x86_gcc2h. A test program showed the real window with the four add-ons, built without and with this change, and worked with the running net_server. The results were the same on both architectures. They ran before the changes to the hostname panel were taken out of this pull request. This branch was then built without them, and the tests marked "(repeated)" were repeated, with the same results.

- **Services (repeated):** FTP with its own port and arguments was turned off and on, reverted, and reverted from another panel, and the services file was read after each step. Also with no entry, with a disabled entry, and with an entry without a command. SSH answered on port 2222 again after being turned off and on; without the change, the connection was refused.
- **Errors:** the services file was replaced by a directory (repeated), and creating the `sshd` user was made to fail.
- **State in the list:** 40 clicks per build, half of them with the processors busy. The list always matched net_server 1.5 seconds later.
- **The application itself** (repeated), with the add-ons built from this branch, opened its window and quit normally.

## Known limits

- If a service is enabled but can't be started, for example because its port is taken, the list says "off" while the button says "Disable". The button used to stay at "Enable", and there is still no message about the reason.
- Turning on a service that had no entry and using Revert leaves a disabled entry in the file.
- Comments in the services file are lost when the application saves it, as before.
- Revert in the IPv4 and IPv6 panels is not part of this.
- Not tested: arm64 and riscv64.

🤖 Generated with [Claude Code](https://claude.com/claude-code)


