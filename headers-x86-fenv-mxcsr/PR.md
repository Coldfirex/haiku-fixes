# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: headers: store MXCSR into a 32-bit variable in x86 feclearexcept()

Target: RenkuOS/Source `main`. 1 commit(s), 1 file changed, 1 insertion(+), 1 deletion(-).
Branch: Coldfirex/Source `headers-x86-fenv-mxcsr`. Part of the stress-ng batch.

### headers: store MXCSR into a 32-bit variable in x86 feclearexcept()

The inline feclearexcept() in the 32-bit x86 <fenv.h> declared the
local it stores the SSE control/status register into as short, but
stmxcsr always writes 32 bits, so every call overwrote 2 bytes of the
caller's stack frame. With the stack protector this aborts: stress-ng's
sigfpe stressor, which calls feclearexcept(FE_ALL_EXCEPT) from its
SIGFPE handler, dies at once in __stack_chk_fail ("Stack overflow
detected! Aborting stress-ng.") on x86_gcc2, and a function that only
calls feclearexcept(FE_ALL_EXCEPT), built with -fstack-protector-all,
aborts on its first return. Without the stack protector the 2 bytes
silently corrupt whatever the compiler put next to the variable.

Declare it uint32_t, as the other functions in this header (int) and
the x86_64 header (uint32_t) already do. FreeBSD, where this header
comes from, uses a 32-bit int too. Code that includes <fenv.h> has to
be rebuilt to pick up the fix.


## How this was tested

stress-ng `sigfpe` (32-bit) stack smash. fenvclear.c: stock aborts with a stack-protector failure, patched clean.

Whole batch (this and the other stress-ng fixes): full stress-ng regression (all categories) on x86_64 and x86_gcc2 VMs, no panics, only known failures; laptop (x86_64, real hardware): every stressor alone, 111 random mix rounds, 10 reboots. Built on main 398eb8004 for x86_64 and x86_gcc2.

Assisted-by: Claude Opus 5.5
