# tcp: retry the first SYN when it could not be queued

PR: https://github.com/RenkuOS/Source/pull/2682 (opened 2026-12-31), branch tcp-connect-send-queue-full, head 53da6120eb, one commit on main a9d43d758f. Owner "Network Testing - Torrent-like".

## Checked for duplicates (2026-12-31)

RenkuOS open PRs, issues and main, Haiku master, air/OS, R5OS: nobody fixes this, all have the same code. #124 (rainygirl) proposed the same
handling and was closed by its author the same day; named in the PR. #2635, #2633, #2614, #2435, #2362 and #2361 touch the same file and merge
without conflicts. #2170 conflicts with main by itself. Linux (tcp_connect) and FreeBSD (tcp_output, ENOBUFS) also leave it to the timer.

## Done

- Laptop, Wi-Fi, before and after: evidence/laptop-wifi.txt.
- VMs, x86_64 and x86_gcc2h: evidence/vm.txt.
- Timeout reset on a reused socket, with and without, both architectures: evidence/reconnect-backoff.txt, test/.
- The load program and all other results: ../../net-torrent-load/.
- Review: renkuos-code-reviewer on Opus (first version, and the final one: no defects) and /code-review (two notes: the timeout reset was added,
  the other is a known limit in the PR).

## Open

- Reviews.
