Title: x86_cstates: give each C-state its own MWAIT hint
Branch: cstates-mwait-hint

`init_cstates()` numbers the MWAIT hints by each state's position in its own list (0x00, 0x10, 0x20, ...), not by the C-state. CPUID leaf 5 EDX bits 4n+3:4n give the number of sub-states of MWAIT C-state n, and the hint for that state has n - 1 in bits 7:4 (Intel SDM, MWAIT). The two numberings only match while no state is missing.

The driver removes states itself: on Skylake (model 0x5e) the quirk clears states 5 and 6, which are C8 and C9 on these CPUs (Linux `intel_idle`'s Skylake table: hints 0x00 C1, 0x10 C3, 0x20 C6, 0x30 C7s, 0x40 C8, 0x50 C9, 0x60 C10). Five states remain, and the driver numbers them 0x00 to 0x40. So the deepest one, state 7 (C10, hint 0x60), is entered with hint 0x40, which is C8: the state the quirk is meant to avoid. C10 is never used. On any CPU whose leaf 5 skips a state, every state after the gap gets the hint of a shallower one.

This change uses `(i - 1) << 4`. Nothing changes on CPUs whose leaf 5 has no gap. The idle path and `cstates_wait()` use `sCStates[0].fCode`, which is still the shallowest available state.

Haiku master has the same code.

## Revert plan

Revert the commit. Nothing else depends on it. Without it, CPUs with a gap in their MWAIT states (Skylake model 0x5e after the quirk) again enter shallower states than the driver intends.

## How this was tested

The numbering, with the driver's loop copied into a small program and fed CPUID leaf 5 values:

| leaf 5 EDX | state | old hint | new hint (SDM) |
|---|---|---|---|
| 0x11142120 (Kaby Lake, no gap) | 1-7 | 0x00-0x60 | 0x00-0x60, the same |
| 0x11142120 as model 0x5e (quirk clears 5 and 6) | 7 | 0x40 | 0x60 |
| 0x11140120 (no state 3) | 4, 5, 6, 7 | 0x20, 0x30, 0x40, 0x50 | 0x30, 0x40, 0x50, 0x60 |

On real hardware, no Skylake model 0x5e machine was available, only a Dell XPS 15 9560 (Intel i7-7700HQ, Kaby Lake model 0x9e, leaf 5 EDX 0x11142120, so no gap and the same hints before and after). That run checks that nothing else changed: the RenkuOS nightly built 2026-12-08 (`uname`: hrev60072+2027, a build number: Haiku hrev60072 plus 2027 RenkuOS commits, not a date; package revision 18) with its own kernel and driver, then with a kernel and `x86_cstates` built from main a9dd97a717 plus this change. The driver loads and reports the same states ("using x86 C-States: C0, C1, C2, C3, C4, C5, C6, C7"). Wake-up latency of a thread blocked in `pthread_cond_wait()` or `poll()` on a pipe, mean of 3 runs of 2000 wake-ups each:

| gap between wake-ups | cond, before | cond, after | pipe, before | pipe, after |
|---|---|---|---|---|
| 0.2 ms | 4.1 us | 3.9 us | 5.3 us | 5.4 us |
| 2 ms | 55.5 us | 35.5 us | 55.7 us | 58.4 us |
| 5 ms | 49.7 us | 30.6 us | 42.4 us | 58.5 us |

The runs vary by about 20 us at 2 and 5 ms (single runs from 31 to 72 us), so these are the same within noise, as expected with the same hints.

32-bit: `x86_cstates` builds with gcc2 on an x86_gcc2 hybrid system, no warnings in the changed file.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
