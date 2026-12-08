# headers: store MXCSR into a 32-bit variable in x86 feclearexcept()

Found by stress-ng `sigfpe` on 32-bit x86: the stressor aborts at once with "Stack overflow detected!" (stress-ng's
__stack_chk_fail). The inline feclearexcept() in headers/posix/arch/x86/fenv.h declares `short __mxcsr` but `stmxcsr`
stores 32 bits: 2 bytes of the caller's frame are overwritten on every call.

- FreeBSD (origin of the header) and the RenkuOS x86_64 header use a 32-bit variable.
- Reproducer: fenvclear.c; build with `setarch x86 gcc -O2 -fstack-protector-all -c` then link without the flag.
- Apps that include <fenv.h> (HaikuPorts stress-ng) need a rebuild to pick it up.
