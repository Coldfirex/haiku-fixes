/* fenvclear.c: feclearexcept() from <fenv.h> on 32-bit x86 stores the 32-bit MXCSR into a 16-bit local, overwriting
   2 bytes of the caller's frame. Two guard bytes around nothing but the inline function's locals show it; build with
   -fstack-protector-all (compile only, link without it) and it aborts in __stack_chk_fail. */
#include <fenv.h>
#include <stdio.h>
static __attribute__((noinline)) int clear(void)
{
	return feclearexcept(FE_ALL_EXCEPT);
}
int main(void)
{
	for (int i = 0; i < 1000; i++)
		clear();
	printf("1000 feclearexcept() calls, no stack smash\n");
	return 0;
}
