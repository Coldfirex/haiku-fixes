## Summary

Three bugs in the Time preferences can set the clock wrong by hours, or to 1970.

- **Revert:**
  - **Cause:** it always set the clock to the time from when Time was started plus the time since then, even if only a time zone setting was reverted. It did that before it restored the time zone and the "Hardware clock set to" setting. Restoring those can make the kernel adjust the clock, so it was then off by hours. It also undid corrections made by others, and could lose up to almost two seconds.
  - **Change:** the clock is only set if the date or time was changed by hand in Time, after the time zone settings are restored, and in microseconds.
- **February 29:**
  - **Cause:** changing the year to one without that day gave an invalid date. `BDateTime::Time_t()` returns -1 for it, and the clock was set to that.
  - **Change:** February 28 is used then, like when the month is changed. Years before 1970 can't be set any more. If there still is no valid time, for example after 2037 with a 32-bit `time_t`, the clock is left alone and the current date is shown again.
- **Minute hand:**
  - **Cause:** dragging it to just left of 12 rounded the minutes up to 60, which moved the clock an hour ahead. At 23:30 this set 00:00 of the same day.
  - **Change:** the minutes are rounded to the nearest one, and 60 becomes 0.

The year limits are in the shared `DateEdit` control.

## Revert plan

Revert the three commits. They can also be reverted one by one, the last one first. Nothing else depends on them, and no settings are changed.

## How this was tested

Time built from `main` (a9d43d758f) without and with these changes, on hrev60072+4859 (built 2026-12-29) in QEMU, x86_64 and x86_gcc2h, with key and mouse messages sent to the application. The x86_gcc2h versions were compiled by hand with `g++-x86`, not with jam, and with empty ICU headers, as Time includes but doesn't use them. The time zone was Aruba (GMT-4). Except where noted, the results are the same on both architectures.

| | Before | With this change |
|---|---|---|
| Hardware clock from local time to GMT, Revert | clock 4 hours ahead | right |
| Hardware clock from GMT to local time, Revert | clock 4 hours behind | right |
| Time zone changed to Bahamas with the hardware clock on local time, Revert | clock 1 hour behind | right |
| Clock corrected by 1 hour outside of Time, Revert | correction undone | correction kept |
| Month changed, Revert | 0.4 seconds behind | right |
| Month and hardware clock setting changed, Revert | clock 4 hours ahead | right |
| Nothing changed, Revert message sent | 0.2 seconds behind | right |
| 2028-02-29, year up | 1970-01-01 00:00 GMT | 2029-02-28 |
| 2028-02-29, year down | 1970-01-01 00:00 GMT | 2027-02-28 |
| 1970-06-15, year down | 1970-01-01 00:00 GMT | 1970-06-15 |
| 2037-06-15, year up (x86_gcc2h) | 1902 | 2037-06-15 |
| Minute hand from 10:30 to just left of 12 | 11:00 | 10:00 |
| Minute hand from 23:30 to just left of 12 | 00:00 of the same day | 23:00 |

- **Still works:** from 2037, year up gives 2038 on x86_64, as before.
- **Each commit** builds on its own (x86_64).
- **After the review** the last commit was changed to use the public `set_real_time_clock_usecs()`. The tests were repeated with it, compiled by hand on both architectures (x86_64 on hrev60072+4281 this time), with the same results.

## Known limits

- Revert doesn't undo a correction made with Synchronize alone. If the clock was changed by hand in Time before that, it undoes both.
- The Revert button stays disabled if only the time zone was changed, as before. #2671 changes that.
- Typing a year on February 29 applies each digit on its own, so typing 32 in 2028 goes through 2003 and ends at 2032-02-28, although 2032 is a leap year (by reading, not tested).
- Not tested: arm64 and riscv64.

🤖 Generated with [Claude Code](https://claude.com/claude-code)


