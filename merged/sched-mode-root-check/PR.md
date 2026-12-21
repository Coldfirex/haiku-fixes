Title: scheduler: only root may change the scheduler mode
Branch: sched-mode-root-check

`set_scheduler_mode()` switches the whole system between low latency and power saving mode. Through `cpu_set_scheduler_mode()` that also changes the cpufreq and cpuidle policies. `_user_set_scheduler_mode()` doesn't check the caller, so any team, whatever its user ID, can do it. A team running as another user can, for example, keep a machine in power saving mode. The comparable system-wide syscall, `_user_set_cpu_enabled()`, already requires an effective user ID of 0.

This change adds the same check: `set_scheduler_mode()` returns `B_PERMISSION_DENIED` unless the caller's effective user ID is 0. `get_scheduler_mode()` stays open to everyone. The check comes after the one for jailed teams (#1287), which still get `B_NOT_ALLOWED`, root or not.

Nothing changes for the desktop: ProcessController (its scheduler mode menu and the mode it restores at start) and the power daemon's lid handling run as root on a standard install.

Haiku master has the same code.

## Revert plan

Revert the commit. Nothing depends on it. Any team can then change the scheduler mode again.

## How this was tested

Dell XPS 15 9560 (Intel i7-7700HQ), RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, which is a build number, Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18) with its kernel replaced by one built from main f3139561f5, this change, the index fix from #1296 ("scheduler: don't pick a negative core in the latency estimate"), and a test-only logging commit for that fix.

A test program, run as root, switches to the other mode and back, tries an invalid mode, and then forks a child that drops to user and group ID 1000 and tries to switch the mode:

| | root: switch and back | root: mode 7 | uid 1000: `get_scheduler_mode()` | uid 1000: `set_scheduler_mode()` |
|---|---|---|---|---|
| stock nightly (2026-12-08) | `B_OK`, both | `B_BAD_VALUE` | works | `B_OK`, the machine switched to power saving |
| with this change | `B_OK`, both | `B_BAD_VALUE` | works | `B_PERMISSION_DENIED`, mode unchanged |

The syslog of the changed kernel shows the root switches (`scheduler: switching to power saving mode`, then back to low latency).

32-bit: `kernel_x86` builds with gcc2 on an x86_gcc2 hybrid system (main f3139561f5 plus both scheduler changes and the test-only commit), with no warnings in `scheduler.cpp`. A QEMU x86_gcc2 VM with 2 cores (RenkuOS nightly built 2026-12-06, same build number hrev60072+2027, package revision 1) booted that kernel. The same test program gave the same results as on 64-bit: on the stock kernel the uid 1000 child switched the mode with `B_OK`, on the changed kernel it got `B_PERMISSION_DENIED` and the mode stayed unchanged; root switched both ways on both.

Rebased on main cd6dde9dff (2026-12-17) after #1287 added the jail check in the same place, and tested again on two QEMU VMs with 2 cores, x86_64 and x86_gcc2. Each booted a kernel built from that main without and then with this change, with the rest of the system from an older nightly (`uname`: hrev60072+2732, a build number). The results were the same on both VMs:

| | main | with this change |
|---|---|---|
| root: switch and back | `B_OK`, both | `B_OK`, both |
| uid 1000: `set_scheduler_mode()` | `B_OK`, the mode changed | `B_PERMISSION_DENIED`, mode unchanged |
| jailed team, root or uid 1000 | `B_NOT_ALLOWED` | `B_NOT_ALLOWED` |

`team_jail_test` gave the same output with and without this change. On these VMs two of its network checks fail with both kernels (and with them its final check), because the network add-ons were still the older ones, without the checks from #1287.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)

