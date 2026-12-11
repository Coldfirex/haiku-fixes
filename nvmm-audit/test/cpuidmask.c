/*
 * cpuidmask: do the NVMM ioctls that copy a structure in or out of the
 * kernel work?
 * - NVMM_VCPU_CONF_CPUID del/set masks and exits (real-mode guest: cpuid; hlt)
 * - the configuration the caller passes must come back unchanged
 *   (if it changes, the kernel wrote its own memory into it)
 * - NVMM_CTL_MACH_INFO must return the machine's vCPU count and RAM
 */
#include <sys/mman.h>
#include <err.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <nvmm.h>
#include <nvmm_ioctl.h>

static int leaked;

/* mode 0: plain, 1: del bit, 2: set bit, 3: exit to us */
static uint32_t
run(uint32_t leaf, int mode, uint32_t bit)
{
	static const uint8_t instr[] = {
		0x66, 0x0f, 0xa2,	/* cpuid (32-bit eax) */
		0xf4			/* hlt */
	};
	struct nvmm_machine mach;
	struct nvmm_vcpu vcpu;
	struct nvmm_vcpu_conf_cpuid c, copy;
	uintptr_t hva;
	uint32_t edx;

	if (nvmm_machine_create(&mach) == -1 ||
	    nvmm_vcpu_create(&mach, 0, &vcpu) == -1)
		err(1, "create");
	hva = (uintptr_t)mmap(NULL, 4096, PROT_READ|PROT_WRITE,
	    MAP_ANON|MAP_PRIVATE, -1, 0);
	if (nvmm_hva_map(&mach, hva, 4096) == -1 ||
	    nvmm_gpa_map(&mach, hva, 0xFFFF0000, 4096, PROT_READ|PROT_EXEC) == -1)
		err(1, "map");
	memcpy((void *)hva, instr, sizeof(instr));
	if (mode != 0) {
		memset(&c, 0, sizeof(c));
		c.leaf = leaf;
		if (mode == 1) {
			c.mask = 1;
			c.u.mask.del.edx = bit;
		} else if (mode == 2) {
			c.mask = 1;
			c.u.mask.set.edx = bit;
		} else
			c.exit = 1;
		memcpy(&copy, &c, sizeof(c));
		if (nvmm_vcpu_configure(&mach, &vcpu, NVMM_VCPU_CONF_CPUID, &c) == -1)
			err(1, "configure");
		if (memcmp(&copy, &c, sizeof(c)) != 0)
			leaked++;
	}
	nvmm_vcpu_getstate(&mach, &vcpu, NVMM_X64_STATE_GPRS);
	vcpu.state->gprs[NVMM_X64_GPR_RIP] = 0;
	vcpu.state->gprs[NVMM_X64_GPR_RAX] = leaf;
	vcpu.state->gprs[NVMM_X64_GPR_RCX] = 0;
	nvmm_vcpu_setstate(&mach, &vcpu, NVMM_X64_STATE_GPRS);
	for (;;) {
		if (nvmm_vcpu_run(&mach, &vcpu) == -1)
			err(1, "run");
		if (vcpu.exit->reason == NVMM_VCPU_EXIT_NONE)
			continue;
		if (vcpu.exit->reason == NVMM_VCPU_EXIT_CPUID) {
			/* answer the exit ourselves, as a VMM would */
			nvmm_vcpu_getstate(&mach, &vcpu, NVMM_X64_STATE_GPRS);
			vcpu.state->gprs[NVMM_X64_GPR_RDX] = 0x12345678;
			vcpu.state->gprs[NVMM_X64_GPR_RIP] = vcpu.exit->u.insn.npc;
			nvmm_vcpu_setstate(&mach, &vcpu, NVMM_X64_STATE_GPRS);
			continue;
		}
		if (vcpu.exit->reason != NVMM_VCPU_EXIT_HALTED)
			errx(1, "exit reason 0x%lx",
			    (unsigned long)vcpu.exit->reason);
		break;
	}
	nvmm_vcpu_getstate(&mach, &vcpu, NVMM_X64_STATE_GPRS);
	edx = vcpu.state->gprs[NVMM_X64_GPR_RDX];
	nvmm_machine_destroy(&mach);
	return edx;
}

int
main(void)
{
	struct nvmm_machine m;
	struct nvmm_vcpu v0, v1;
	struct nvmm_ctl_mach_info info;
	uint32_t plain, del, set, leaf1, leaf1del, ex;
	uintptr_t hva;
	int bad = 0;

	/* root access: NVMM_IOC_CTL needs it */
	if (nvmm_root_init() == -1)
		err(1, "nvmm_root_init");

	plain = run(0x80000001, 0, 0);
	del = run(0x80000001, 1, 1u << 20);
	set = run(0x80000001, 2, 1u << 0);
	printf("leaf 0x80000001 edx: plain %08x, del XD %08x, set bit0 %08x\n",
	    plain, del, set);
	if (!(plain & (1u << 20)))
		printf("  note: XD not visible even without a mask\n");
	if (del & (1u << 20)) {
		printf("  FAIL: del mask not applied\n");
		bad = 1;
	}
	if (!(set & 1)) {
		printf("  FAIL: set mask not applied\n");
		bad = 1;
	}
	leaf1 = run(1, 0, 0);
	leaf1del = run(1, 1, 1u << 25 /* SSE */);
	printf("leaf 1 edx: plain %08x, del SSE %08x\n", leaf1, leaf1del);
	if (leaf1del & (1u << 25)) {
		printf("  FAIL: leaf 1 del mask not applied\n");
		bad = 1;
	}
	ex = run(0x80000001, 3, 0);
	printf("leaf 0x80000001 with exit: edx %08x (VMM answered 12345678)\n", ex);
	if (ex != 0x12345678) {
		printf("  FAIL: CPUID exit not taken\n");
		bad = 1;
	}
	printf("configuration changed by the kernel in %d of 4 calls\n", leaked);
	if (leaked) {
		printf("  FAIL: kernel wrote over the caller's configuration\n");
		bad = 1;
	}

	/* NVMM_CTL_MACH_INFO on a machine with 2 vCPUs and 3 pages of RAM */
	if (nvmm_machine_create(&m) == -1)
		err(1, "create");
	if (nvmm_vcpu_create(&m, 0, &v0) == -1 ||
	    nvmm_vcpu_create(&m, 1, &v1) == -1)
		err(1, "vcpu");
	hva = (uintptr_t)mmap(NULL, 3 * 4096, PROT_READ|PROT_WRITE,
	    MAP_ANON|MAP_PRIVATE, -1, 0);
	if (nvmm_hva_map(&m, hva, 3 * 4096) == -1)
		err(1, "hva");
	memset(&info, 0xa5, sizeof(info));
	info.machid = m.machid;
	if (nvmm_ctl(NVMM_CTL_MACH_INFO, &info, sizeof(info)) == -1)
		err(1, "nvmm_ctl");
	printf("mach info: machid %u nvcpus %u nram %llu pid %d time %lld\n",
	    (unsigned)info.machid, info.nvcpus, (unsigned long long)info.nram,
	    (int)info.pid, (long long)info.time);
	if (info.machid != m.machid || info.nvcpus != 2
	    || info.nram != 3 * 4096) {
		printf("  FAIL: wrong machine information\n");
		bad = 1;
	}
	nvmm_machine_destroy(&m);

	printf("RESULT: %s\n", bad ? "FAIL" : "ok");
	return bad;
}
