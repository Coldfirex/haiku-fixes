Title: nvmm: save the guest FPU with FXSAVE on CPUs without XSAVE
Branch: nvmm-fpu-without-xsave

On a CPU that has VMX with EPT, or SVM with NPT, but no XSAVE, the first vCPU run entered the kernel debugger. That covers Intel Nehalem and Westmere and AMD family 10h (Phenom II, Athlon II).

On such CPUs `haiku_get_xsave_mask()` returns 0, so the VMX and SVM backends save and restore the guest FPU with a feature mask of 0. `haiku_save_fpu()` and `haiku_restore_fpu()` only handled the x87 and x87|SSE masks and panicked on any other.

The fix uses FXSAVE/FXRSTOR for a mask of 0, as NetBSD's `fpu_area_save()` and `fpu_area_restore()` do without XSAVE. The guest still has x87 and SSE, and every x86_64 CPU has FXSAVE. The backends already skip their XCR0 handling for a 0 mask.

Haiku master has the same code.

## Revert plan

Revert the commit. Nothing depends on it.

## How this was tested

I have no CPU without XSAVE. Instead, I simulated one: a test build of this branch with a one-line test-only change made `haiku_get_xsave_mask()` return 0. NVMM's guest CPUID leaf 0xd confirmed the 0 mask: it returned the host's values (eax 0x1f) instead of the masked 0x3 that the normal build reports.

On a Dell XPS 15 9560 (Intel i7-7700HQ, CPUID 906E9, VMX with EPT), running a kernel and nvmm driver built from main 5aaed4d862. The test program is `nvstress fpu` (in the hf record): two guests each load xmm0 and exit to the host. The host checks the guest's xmm0, writes a new xmm1 and uses the FPU itself. The guest then stores xmm1, and the host checks the stored value. Every round uses new random values.

| Build | Rounds (20 s) | Mismatches |
|---|---|---|
| main | 6.18 M | 0 |
| this change | 6.06 M | 0 |
| this change, mask forced to 0 | 6.35 M | 0 |

With the mask forced to 0, the in-tree io_assist / mem_assist tests (all 52), the signal test and preempt_race also pass. Main with a 0 mask reaches the `panic()` in `haiku_restore_fpu()` on the first guest entry; I did not run that.

32-bit: not applicable. NVMM is built and packaged for x86_64 only.

## Known limits

- Tested on a simulated CPU without XSAVE, not on a Nehalem, Westmere or family 10h machine.

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
