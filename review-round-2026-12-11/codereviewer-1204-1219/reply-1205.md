Howdy! Thanks for the review. Both points are addressed in the last commit (force-pushed as 7139167eda):

- **fd reuse in Unset():** the reader's own close() and Unset()'s check-then-shutdown() now happen under a small socket lock in the private struct, so Unset() can no longer shut down a descriptor number the reader has just closed. I kept the reader closing the socket rather than only shutting it down. That way a send after the reader has ended still fails quietly on a closed descriptor, and doesn't hit a shut-down socket (EPIPE/SIGPIPE).
- **Shared connection:** the comment in Unset() now says that a messenger made from a BSocket shares the connection, so destroying it also ends that connection for the BSocket.

Re-run, with each library built from main alone or from this branch alone, on x86_64 and on x86_gcc2 with both compilers:
- The soak gave 0 errors.
- The destroy-while-connected loop with the TCP fix installed passed 300/300 rounds.

#1219 was rebased onto this.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
