Howdy!

Closing this: #962 (wainohito, merged 2026-12-13) fixed the same leak in the same block. Since then main's `_SendMessage()` flags the cached reply port slot as available again after it replaces the port, which is all this PR did. The rebase onto main conflicts only because of that.

The one difference is when `create_port()` fails while replacing the port. This PR kept the slot in use. Main frees it with a negative port id, so the next synchronous send that gets that slot fails once in `set_port_owner()`, and the error path then makes a new port. That only happens when the system is out of ports, where a one-off reply port would fail too, so I don't think it needs a change of its own.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
