## Summary

ActivityMonitor showed absurd rates when a counter got smaller.

- **Network:** the total drops when an interface is removed or its counters are reset. The difference was then calculated as a huge unsigned number, for example 8,388,608.00 TiB/s, which also ruined the scale of the graph. It now counts as 0 for that one sample.
- **Page faults:** the counter has 32 bits and starts again at 0 after about 4 billion page faults. The rate is now right in that case, too.

## Revert plan

Revert the commit of this pull request. Nothing else depends on it.

## How this was tested

A small test program built from the sources of the app, from `main` and with this change, ran on VMs with x86_64 (2 CPUs) and x86_gcc2h (2 CPUs, both gcc2 and the secondary x86 compiler), hrev60072+4281 (built 2026-12-25). The results were the same everywhere, apart from small differences in memory use. The branch also builds alone without warnings (`-Wall`) with all three compilers. The change was tested together with my other ActivityMonitor pull requests opened at the same time; they do not depend on each other.

| Case | Interval | Before | With this change |
|---|---|---|---|
| Network total drops by 30 MB | 100 to 500 ms | 0 bytes/s | 0 bytes/s |
| | 1 s | about -30,000,000 bytes/s | 0 bytes/s |
| | 2 s | 8,388,608.00 TiB/s | 0 bytes/s |
| | 10 s | 1,677,721.60 TiB/s | 0 bytes/s |
| Page fault counter wraps, 1296 new faults | 100 ms | 0.0 faults/s | 12,960.0 faults/s |
| | 1 s | 0.0 faults/s | 1,296.0 faults/s |

Known limits: a new interface whose counters are not 0 still causes one high value, as before.

Not tested: removing a real network interface. The counter values were given to the classes of the app.

Assisted-by: Claude Opus 5.6

🤖 Generated with [Claude Code](https://claude.com/claude-code)
