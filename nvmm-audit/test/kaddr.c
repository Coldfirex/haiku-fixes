/*
 * kaddr: NVMM ioctls given a kernel address where a user address belongs
 * must fail with EFAULT and must not read or write kernel memory.
 * - NVMM_IOC_VCPU_CONFIGURE (NVMM_VCPU_CONF_CPUID): conf = kernel address
 * - NVMM_IOC_CTL (NVMM_CTL_MACH_INFO): data = kernel address
 * Then the same calls with user addresses must still work.
 */
#include <OS.h>
#include <sys/mman.h>
#include <errno.h>
#include <err.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <nvmm.h>

int
main(void)
{
	struct nvmm_machine mach;
	struct nvmm_vcpu vcpu;
	struct nvmm_vcpu_conf_cpuid c;
	struct nvmm_ctl_mach_info info;
	area_info ai;
	ssize_t cookie = 0;
	void *kaddr = NULL;
	int bad = 0, r, e;

	/* the kernel image: mapped and readable */
	while (get_next_area_info(B_SYSTEM_TEAM, &cookie, &ai) == B_OK) {
		if (strstr(ai.name, "kernel_") != NULL && ai.size >= 4096) {
			kaddr = ai.address;
			break;
		}
	}
	if (kaddr == NULL)
		errx(1, "no kernel area");
	printf("kernel area '%s' at %p\n", ai.name, kaddr);

	if (nvmm_root_init() == -1)
		err(1, "nvmm_root_init");
	if (nvmm_machine_create(&mach) == -1 ||
	    nvmm_vcpu_create(&mach, 0, &vcpu) == -1)
		err(1, "create");

	r = nvmm_vcpu_configure(&mach, &vcpu, NVMM_VCPU_CONF_CPUID, kaddr);
	e = errno;
	printf("VCPU_CONFIGURE conf=kernel: %d (%s)\n", r, r ? strerror(e) : "ok");
	if (r != -1 || e != EFAULT) {
		printf("  FAIL: expected EFAULT\n");
		bad = 1;
	}

	r = nvmm_ctl(NVMM_CTL_MACH_INFO, kaddr, sizeof(info));
	e = errno;
	printf("CTL MACH_INFO data=kernel: %d (%s)\n", r, r ? strerror(e) : "ok");
	if (r != -1 || e != EFAULT) {
		printf("  FAIL: expected EFAULT\n");
		bad = 1;
	}

	/* user addresses still work */
	memset(&c, 0, sizeof(c));
	c.mask = 1;
	c.leaf = 0x80000001;
	c.u.mask.del.edx = 1u << 20;
	r = nvmm_vcpu_configure(&mach, &vcpu, NVMM_VCPU_CONF_CPUID, &c);
	printf("VCPU_CONFIGURE conf=user: %d\n", r);
	if (r != 0)
		bad = 1;
	memset(&info, 0, sizeof(info));
	info.machid = mach.machid;
	r = nvmm_ctl(NVMM_CTL_MACH_INFO, &info, sizeof(info));
	printf("CTL MACH_INFO data=user: %d nvcpus %u\n", r, info.nvcpus);
	if (r != 0 || info.nvcpus != 1)
		bad = 1;

	nvmm_machine_destroy(&mach);
	printf("RESULT: %s\n", bad ? "FAIL" : "ok");
	return bad;
}
