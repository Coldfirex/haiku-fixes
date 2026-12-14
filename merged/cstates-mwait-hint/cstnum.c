/* x86_cstates init_cstates() numbering, copied loop, with faked leaf-5 EDX */
#include <stdio.h>
#include <stdint.h>
static void run(const char* what, uint32_t edx, int skylakeQuirk) {
	if (skylakeQuirk && (edx & (0xfu << 28)) != 0)
		edx &= 0xf00fffff;
	printf("%s (EDX after quirk 0x%08x):\n", what, edx);
	int count = 0;
	for (int i = 1; i < 8; i++) {		/* CPUIDLE_CSTATE_MAX = 8 */
		int sub = (edx >> (i * 4)) & 0xf;
		if (sub == 0)
			continue;
		unsigned driver = count * 0x10, sdm = (i - 1) << 4;
		printf("  MWAIT state %d: driver hint 0x%02x, SDM hint 0x%02x%s\n", i,
			driver, sdm, driver != sdm ? "   <-- WRONG" : "");
		count++;
	}
}
int main(void) {
	run("laptop Kaby Lake 0x9e (real leaf 5)", 0x11142120, 0);
	run("same leaf 5 reported as Skylake 0x5e", 0x11142120, 1);
	run("Skylake client typical leaf 5 0x11142120, 0x5e", 0x11142120, 1);
	run("CPU with a natural gap (no state 3)", 0x11140120, 0);
	return 0;
}
