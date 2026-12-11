Howdy! Thanks for the review. Both points are fixed (force-pushed as 01b4e89bd0):

- The description now says 16 checks: 12 wake-ups plus a later select() after each select() waiter. With the stock module, the later select() on the connecting side already passes, which is why it shows 14 failures.
- The test now checks socket() and pthread_create(), and closes the client if accept() fails. A failed setup is reported as such.

Re-run in a snapshot with the module installed: 14 failures with the stock module, and a pass with this change, on x86_64 and on x86_gcc2 with both compilers.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
