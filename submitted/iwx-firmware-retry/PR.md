## Summary

When an Intel AX210 (PCI 8086:2725) is switched off and on again quickly, its firmware sometimes doesn't start. The driver prints "could not load firmware" after a second, and the interface has no link until it is brought up again.

- **Tell the firmware before the reset:** all failures seen came when the card was started a few milliseconds after it was stopped. The driver reset it without warning the running firmware. Now it asks the firmware to get ready first and waits for the answer, up to 200 ms. Linux does the same. It is only done if the firmware file says that the firmware supports it, on the AX210 family with MSI-X, and not after a firmware or hardware error.
- **Start again if it still fails:** the driver resets the card and starts the firmware up to three times instead of once, like Linux.
- **Firmware errors before the firmware has reported back** no longer schedule a restart of the interface, as that would interrupt a connection that the second start has just made possible. If all three starts time out, the interface stays down until it is brought up again. Before, such an error made the driver try again without limit.

Why the firmware fails without the warning is not known; its error log only shows an assert (0x2000031D).

## Revert plan

Revert the two commits, 1712ec179c first. The first one, 12f320ca05, also works alone. Nothing else depends on them, and no settings are changed.

## How this was tested

On a laptop with an AX210, x86_64, hrev60072+4281 (built 2026-12-25), with only the driver replaced. Each round stops `net_server` and starts it again, which switches the card off and on several times, and then waits for an address from DHCP.

| Driver | Rounds with an address | First starts that failed |
|---|---|---|
| Test builds with the second commit only, or the same retry with extra logging | 180 of 180 | 16 of about 760, all worked on the second try |
| Test build with extra logging that asks the firmware first | 100 of 100 | 0 of 409 |
| This change | 60 of 60 | 0 (starts not counted, about 250 in the other runs of 60 rounds) |

- **The answer of the firmware** took 1.5 to 1.8 ms in all 408 stops of the logging build, without a timeout.
- **The version before the last review change** also got an address in 60 of 60 rounds, without a failed start.
- **After these runs** the same check for firmware errors was added to the interrupt handler for MSI. The laptop uses MSI-X, so that code was only built, not run.
- **Builds:** x86_64 and x86_gcc2h. The x86_gcc2h driver was only built, as there is no such card in a 32-bit test machine.

## Known limits

- The retry and the change for errors during a start didn't get used with the final build, because no start failed. The retry was tested with the earlier builds. An error interrupt during a start was never seen.
- Cards of other families don't get the warning, only the retry. They were not tested, and neither was MSI without MSI-X.
- If the firmware is already dead without having reported an error, stopping the card takes up to 200 ms longer.

🤖 Generated with [Claude Code](https://claude.com/claude-code)

