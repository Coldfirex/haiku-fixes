/*
 * Copyright 2026, Alan Shearer, sakison@gmail.com.
 * Distributed under the terms of the MIT License.
 *
 * SPDX-License-Identifier: MIT
 */

/*!	Stress tests for the Haiku glue of the NVMM driver.

	usage: nvstress <test> [args]
	  sig [n]          signals to a thread running a spinning guest:
	                   how long until the handler runs
	  kill [n]         SIGKILL a child running a spinning guest, n times
	  maplock [secs]   guest writes all over its RAM while another thread
	                   unmaps and maps that RAM again (cache vs address
	                   space lock order)
	  maplock2 [secs]  same, plus mapping the same RAM at a second GPA in a
	                   tight loop
	  close            close the nvmm fd while a vCPU runs
	  life [secs [threads]]
	                   create, run and destroy machines in a loop;
	                   compare kernel memory and areas before and after
	  killmap [n]      fork a child that runs maplock, SIGKILL it, n times;
	                   then compare kernel memory and areas
	  fpu [secs [guests]]
	                   guest xmm registers survive exits; host reads and sets
	                   them (FXSAVE/XSAVE path)
	  hvasize          nvmm_hva_map with odd sizes
	  exitbench [secs] I/O exits per second
	  mmiobench [secs] guest reads from a GPA with no memory: EPT exits
	                   that go to user space (MMIO), per second
	  touchbench [rounds]
	                   guest touches 128 pages of fresh RAM per round: cost
	                   of an EPT fault that the kernel resolves
	  kickrace [secs [vcpus]]
	                   vCPUs spin reading one guest page while another thread
	                   remaps it to pages with new tags: each vCPU must see
	                   the new tag at once (TLB flush kicks reach every CPU
	                   running the guest), and never an older one again
*/


#include <errno.h>
#include <err.h>
#include <fcntl.h>
#include <pthread.h>
#include <signal.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>
#include <sys/ioctl.h>

#include <OS.h>

#include <nvmm.h>


#define PAGE_SIZE	4096
#define CODE_GPA	0x1000
#define RAM_GPA		0x10000
#define RAM_SIZE	0x80000

/* jmp $ */
static const uint8_t kSpin[] = { 0xeb, 0xfe };

/*
 * Real mode: write AL to every 4 KB page of 0x10000-0x8ffff, inc al, again.
 *	start:	mov bx, 0x1000
 *	l1:	mov es, bx
 *		mov es:[0], al
 *		add bx, 0x100
 *		cmp bx, 0x9000
 *		jb l1
 *		inc al
 *		jmp start
 */
static const uint8_t kToucher[] = {
	0xbb, 0x00, 0x10,
	0x8e, 0xc3,
	0x26, 0xa2, 0x00, 0x00,
	0x81, 0xc3, 0x00, 0x01,
	0x81, 0xfb, 0x00, 0x90,
	0x72, 0xf0,
	0xfe, 0xc0,
	0xeb, 0xe9,
};


struct guest {
	struct nvmm_machine	mach;
	struct nvmm_vcpu	vcpu;
	uint8_t*			code;
	uint8_t*			ram;
};


static void
guest_init(struct guest* g, const uint8_t* prog, size_t progSize, bool withRam)
{
	struct nvmm_x64_state* state;

	if (nvmm_machine_create(&g->mach) == -1)
		err(1, "nvmm_machine_create");

	g->code = mmap(NULL, PAGE_SIZE, PROT_READ | PROT_WRITE,
		MAP_ANON | MAP_PRIVATE, -1, 0);
	if (g->code == MAP_FAILED)
		err(1, "mmap");
	if (nvmm_hva_map(&g->mach, (uintptr_t)g->code, PAGE_SIZE) == -1)
		err(1, "nvmm_hva_map code");
	memcpy(g->code, prog, progSize);
	if (nvmm_gpa_map(&g->mach, (uintptr_t)g->code, CODE_GPA, PAGE_SIZE,
			PROT_READ | PROT_WRITE | PROT_EXEC) == -1)
		err(1, "nvmm_gpa_map code");

	g->ram = NULL;
	if (withRam) {
		g->ram = mmap(NULL, RAM_SIZE, PROT_READ | PROT_WRITE,
			MAP_ANON | MAP_PRIVATE, -1, 0);
		if (g->ram == MAP_FAILED)
			err(1, "mmap");
		if (nvmm_hva_map(&g->mach, (uintptr_t)g->ram, RAM_SIZE) == -1)
			err(1, "nvmm_hva_map ram");
		if (nvmm_gpa_map(&g->mach, (uintptr_t)g->ram, RAM_GPA, RAM_SIZE,
				PROT_READ | PROT_WRITE) == -1)
			err(1, "nvmm_gpa_map ram");
	}

	if (nvmm_vcpu_create(&g->mach, 0, &g->vcpu) == -1)
		err(1, "nvmm_vcpu_create");
	if (nvmm_vcpu_getstate(&g->mach, &g->vcpu, NVMM_X64_STATE_ALL) == -1)
		err(1, "nvmm_vcpu_getstate");
	state = g->vcpu.state;
	state->segs[NVMM_X64_SEG_CS].selector = 0;
	state->segs[NVMM_X64_SEG_CS].base = 0;
	state->gprs[NVMM_X64_GPR_RIP] = CODE_GPA;
	state->gprs[NVMM_X64_GPR_RAX] = 0;
	if (nvmm_vcpu_setstate(&g->mach, &g->vcpu, NVMM_X64_STATE_ALL) == -1)
		err(1, "nvmm_vcpu_setstate");
}


/*!	Runs the guest once; returns the exit reason, or -1 with errno set
	(Haiku error codes are negative, so -errno would look like a reason). */
static int
guest_run(struct guest* g)
{
	if (nvmm_vcpu_run(&g->mach, &g->vcpu) == -1)
		return -1;
	return (int)g->vcpu.exit->reason;
}


static void
kernel_usage(int64* usedPages, int32* areas, int64* areaBytes)
{
	system_info info;
	area_info area;
	ssize_t cookie = 0;

	get_system_info(&info);
	*usedPages = info.used_pages;
	*areas = 0;
	*areaBytes = 0;
	while (get_next_area_info(B_SYSTEM_TEAM, &cookie, &area) == B_OK) {
		(*areas)++;
		*areaBytes += area.ram_size;
	}
}


// #pragma mark - helpers


static int
find_nvmm_fd(void)
{
	struct stat dev, st;
	if (stat("/dev/misc/nvmm", &dev) != 0)
		return -1;
	for (int fd = 0; fd < 256; fd++) {
		if (fstat(fd, &st) == 0 && st.st_dev == dev.st_dev
			&& st.st_ino == dev.st_ino)
			return fd;
	}
	return -1;
}


// #pragma mark - sig


static volatile int32 sSignals;
static volatile bool sStop;
static volatile int64 sRuns;
static volatile int64 sMemExits;
static volatile int64 sMaps;
static volatile int sRunError;


static void
count_signal(int)
{
	atomic_add((int32*)&sSignals, 1);
}


static void*
spin_thread(void* arg)
{
	struct guest* g = arg;
	while (!sStop) {
		int r = guest_run(g);
		if (r < 0 && errno != EINTR) {
			sRunError = errno;
			break;
		}
		atomic_add64((int64*)&sRuns, 1);
	}
	return NULL;
}


static int
test_sig(int count)
{
	struct guest g;
	pthread_t thread;
	struct sigaction sa;
	bigtime_t worst = 0, total = 0;
	int late = 0, lost = 0;

	memset(&sa, 0, sizeof(sa));
	sa.sa_handler = count_signal;
	sigaction(SIGUSR1, &sa, NULL);

	guest_init(&g, kSpin, sizeof(kSpin), false);
	pthread_create(&thread, NULL, spin_thread, &g);
	snooze(200000);

	for (int i = 0; i < count; i++) {
		int32 before = sSignals;
		bigtime_t start = system_time();
		pthread_kill(thread, SIGUSR1);
		while (sSignals == before && system_time() - start < 2000000)
			;	/* spin: snooze() would hide the latency */
		bigtime_t latency = system_time() - start;
		if (sSignals == before) {
			lost++;
			continue;
		}
		total += latency;
		if (latency > worst)
			worst = latency;
		if (latency > 10000)
			late++;
		snooze(20000);
	}

	sStop = true;
	pthread_kill(thread, SIGUSR1);
	pthread_join(thread, NULL);

	printf("sig: %d signals, %d not handled within 2 s, %d later than 10 ms;"
		" worst %lld us, mean %lld us; %lld guest runs\n", count, lost, late,
		(long long)worst,
		(long long)(count > lost ? total / (count - lost) : 0),
		(long long)sRuns);
	nvmm_machine_destroy(&g.mach);
	printf("RESULT: %s\n", lost == 0 ? "ok" : "FAIL (signals not handled)");
	return lost == 0 ? 0 : 1;
}


// #pragma mark - kill


static int
test_kill(int count)
{
	int failures = 0;
	bigtime_t worst = 0;

	for (int i = 0; i < count; i++) {
		pid_t child = fork();
		if (child == 0) {
			if (nvmm_init() == -1)
				err(1, "nvmm_init");
			struct guest g;
			guest_init(&g, kSpin, sizeof(kSpin), false);
			while (true)
				guest_run(&g);
		}
		snooze(300000);
		bigtime_t start = system_time();
		kill(child, SIGKILL);
		int status;
		pid_t waited = 0;
		while (system_time() - start < 10000000) {
			waited = waitpid(child, &status, WNOHANG);
			if (waited == child)
				break;
			snooze(1000);
		}
		bigtime_t took = system_time() - start;
		if (waited != child) {
			printf("kill: child %d still alive 10 s after SIGKILL\n", child);
			failures++;
			break;
		}
		if (took > worst)
			worst = took;
	}

	printf("kill: %d children, worst time to die %lld us\n", count,
		(long long)worst);
	printf("RESULT: %s\n", failures == 0 ? "ok" : "FAIL (unkillable)");
	return failures != 0;
}


// #pragma mark - maplock


static void*
toucher_thread(void* arg)
{
	struct guest* g = arg;
	while (!sStop) {
		int r = guest_run(g);
		if (r < 0 && errno != EINTR) {
			sRunError = errno;
			break;
		}
		if (r == NVMM_VCPU_EXIT_MEMORY)
			atomic_add64((int64*)&sMemExits, 1);
		atomic_add64((int64*)&sRuns, 1);
	}
	return NULL;
}


static void*
mapper_thread(void* arg)
{
	struct guest* g = arg;
	while (!sStop) {
		if (nvmm_gpa_unmap(&g->mach, (uintptr_t)g->ram, RAM_GPA, RAM_SIZE)
				== -1)
			err(1, "nvmm_gpa_unmap");
		if (nvmm_gpa_map(&g->mach, (uintptr_t)g->ram, RAM_GPA, RAM_SIZE,
				PROT_READ | PROT_WRITE) == -1)
			err(1, "nvmm_gpa_map");
		atomic_add64((int64*)&sMaps, 1);
	}
	return NULL;
}


#define ALIAS_GPA	0x200000

static volatile int64 sAliasMaps;

/*!	maplock2: remap the guest RAM now and then, so that the guest takes
	faults that succeed (vm_soft_fault: address space, then cache) ... */
static void*
paced_mapper_thread(void* arg)
{
	struct guest* g = arg;
	while (!sStop) {
		if (nvmm_gpa_unmap(&g->mach, (uintptr_t)g->ram, RAM_GPA, RAM_SIZE)
				== -1)
			err(1, "nvmm_gpa_unmap");
		if (nvmm_gpa_map(&g->mach, (uintptr_t)g->ram, RAM_GPA, RAM_SIZE,
				PROT_READ | PROT_WRITE) == -1)
			err(1, "nvmm_gpa_map");
		atomic_add64((int64*)&sMaps, 1);
		snooze(500);
	}
	return NULL;
}


/*!	... while this maps the same vmobj elsewhere (os_vmobj_map: cache, then
	address space). It calls the ioctls itself: libnvmm's list of guest
	areas has no lock, and the paced mapper uses it at the same time. */
static void*
alias_mapper_thread(void* arg)
{
	struct guest* g = arg;
	int fd = find_nvmm_fd();
	if (fd < 0)
		errx(1, "nvmm fd not found");

	struct nvmm_ioc_gpa_map map = {
		.machid = g->mach.machid,
		.hva = (uintptr_t)g->ram,
		.gpa = ALIAS_GPA,
		.size = RAM_SIZE,
		.prot = PROT_READ | PROT_WRITE,
	};
	struct nvmm_ioc_gpa_unmap unmap = {
		.machid = g->mach.machid,
		.gpa = ALIAS_GPA,
		.size = RAM_SIZE,
	};
	while (!sStop) {
		if (ioctl(fd, NVMM_IOC_GPA_MAP, &map) == -1)
			err(1, "NVMM_IOC_GPA_MAP alias");
		if (ioctl(fd, NVMM_IOC_GPA_UNMAP, &unmap) == -1)
			err(1, "NVMM_IOC_GPA_UNMAP alias");
		atomic_add64((int64*)&sAliasMaps, 1);
	}
	return NULL;
}


static void*
host_toucher_thread(void* arg)
{
	struct guest* g = arg;
	volatile uint8_t* ram = g->ram;
	uint64 sum = 0;
	while (!sStop) {
		for (size_t off = 0; off < RAM_SIZE; off += PAGE_SIZE)
			sum += ram[off];
	}
	return (void*)(uintptr_t)sum;
}


static int
test_maplock(int seconds, bool quiet, bool alias)
{
	struct guest g;
	pthread_t vcpu, mapper, host, aliasMapper;

	guest_init(&g, kToucher, sizeof(kToucher), true);
	pthread_create(&vcpu, NULL, toucher_thread, &g);
	pthread_create(&mapper, NULL, alias ? paced_mapper_thread : mapper_thread,
		&g);
	if (alias)
		pthread_create(&aliasMapper, NULL, alias_mapper_thread, &g);
	pthread_create(&host, NULL, host_toucher_thread, &g);

	int64 lastRuns = -1, lastMaps = -1;
	int stuck = 0;
	for (int s = 0; seconds == 0 || s < seconds; s++) {
		snooze(1000000);
		int64 runs = sRuns, maps = sMaps;
		if (!quiet && (s % 10 == 9 || s == 0)) {
			printf("%4d s: %lld runs, %lld memory exits, %lld remaps, %lld alias maps\n",
				s + 1, (long long)runs, (long long)sMemExits,
				(long long)maps, (long long)sAliasMaps);
			fflush(stdout);
		}
		if (runs == lastRuns || maps == lastMaps) {
			if (++stuck >= 10) {
				printf("maplock: no progress for 10 s (runs %lld -> %lld, "
					"remaps %lld -> %lld)\nRESULT: FAIL (hang)\n",
					(long long)lastRuns, (long long)runs,
					(long long)lastMaps, (long long)maps);
				fflush(stdout);
				_exit(2);
			}
		} else
			stuck = 0;
		lastRuns = runs;
		lastMaps = maps;
		if (sRunError != 0)
			errx(1, "vcpu_run: %s", strerror(sRunError));
	}

	sStop = true;
	pthread_join(vcpu, NULL);
	pthread_join(mapper, NULL);
	pthread_join(host, NULL);
	if (alias)
		pthread_join(aliasMapper, NULL);
	printf("maplock: %lld runs, %lld memory exits, %lld remaps\n"
		"RESULT: ok\n", (long long)sRuns, (long long)sMemExits,
		(long long)sMaps);
	nvmm_machine_destroy(&g.mach);
	return 0;
}


// #pragma mark - close




static int
test_close(void)
{
	struct guest g;
	pthread_t thread;

	guest_init(&g, kSpin, sizeof(kSpin), false);
	int fd = find_nvmm_fd();
	if (fd < 0)
		errx(1, "nvmm fd not found");
	pthread_create(&thread, NULL, spin_thread, &g);
	snooze(300000);

	int64 runsBefore = sRuns;
	bigtime_t start = system_time();
	int closed = close(fd);
	bigtime_t closeTook = system_time() - start;
	printf("close: close() returned %d after %lld us\n", closed,
		(long long)closeTook);

	start = system_time();
	while (sRunError == 0 && system_time() - start < 5000000)
		snooze(1000);
	printf("close: vcpu thread %s after %lld us (%lld runs after close)\n",
		sRunError != 0 ? strerror(sRunError) : "STILL RUNNING",
		(long long)(system_time() - start), (long long)(sRuns - runsBefore));

	sStop = true;
	pthread_join(thread, NULL);
	printf("RESULT: %s\n", sRunError != 0 ? "ok" : "FAIL (guest runs on)");
	return sRunError == 0;
}


// #pragma mark - life


static void*
life_thread(void* arg)
{
	int64* iterations = arg;
	while (!sStop) {
		struct guest g;
		guest_init(&g, kToucher, sizeof(kToucher), true);
		for (int i = 0; i < 20; i++) {
			int r = guest_run(&g);
			if (r < 0 && errno != EINTR)
				err(1, "vcpu_run");
		}
		struct nvmm_vcpu vcpu2;
		if (nvmm_vcpu_create(&g.mach, 1, &vcpu2) == -1)
			err(1, "nvmm_vcpu_create 1");
		if (nvmm_machine_destroy(&g.mach) == -1)
			err(1, "nvmm_machine_destroy");
		munmap(g.code, PAGE_SIZE);
		munmap(g.ram, RAM_SIZE);
		(*iterations)++;
	}
	return NULL;
}


static void
print_usage_delta(const char* name, int64 pages0, int32 areas0, int64 bytes0)
{
	int64 pages1, bytes1;
	int32 areas1;
	kernel_usage(&pages1, &areas1, &bytes1);
	printf("%s: used pages %+lld, kernel areas %+d, kernel area RAM %+lld KB\n",
		name, (long long)(pages1 - pages0), (int)(areas1 - areas0),
		(long long)((bytes1 - bytes0) / 1024));
}


static int
test_life(int seconds, int threads)
{
	pthread_t thread[64];
	int64 iterations[64] = { 0 };
	int64 pages0, bytes0;
	int32 areas0;

	/* warm up once, so first-use allocations don't count */
	{
		struct guest g;
		guest_init(&g, kToucher, sizeof(kToucher), true);
		guest_run(&g);
		nvmm_machine_destroy(&g.mach);
		munmap(g.code, PAGE_SIZE);
		munmap(g.ram, RAM_SIZE);
	}
	kernel_usage(&pages0, &areas0, &bytes0);

	for (int i = 0; i < threads; i++)
		pthread_create(&thread[i], NULL, life_thread, &iterations[i]);
	snooze((bigtime_t)seconds * 1000000);
	sStop = true;
	int64 total = 0;
	for (int i = 0; i < threads; i++) {
		pthread_join(thread[i], NULL);
		total += iterations[i];
	}
	snooze(500000);
	printf("life: %lld machines created and destroyed by %d threads\n",
		(long long)total, threads);
	print_usage_delta("life", pages0, areas0, bytes0);
	return 0;
}


// #pragma mark - killmap


static int
test_killmap(int count)
{
	int64 pages0, bytes0;
	int32 areas0;

	/* Keep the driver loaded (a plain open, not libnvmm: the children
	 * call nvmm_init() themselves) and let one child warm up, so the
	 * driver image, its per-CPU areas and the kernel stack cache don't
	 * count as a leak. */
	int keep = open("/dev/misc/nvmm", O_RDONLY | O_CLOEXEC);
	if (keep < 0)
		err(1, "open /dev/misc/nvmm");
	pid_t warm = fork();
	if (warm == 0) {
		close(keep);
		if (nvmm_init() == -1)
			err(1, "nvmm_init");
		test_maplock(0, true, true);
		_exit(0);
	}
	snooze(300000);
	kill(warm, SIGKILL);
	waitpid(warm, NULL, 0);
	snooze(500000);
	kernel_usage(&pages0, &areas0, &bytes0);

	for (int i = 0; i < count; i++) {
		pid_t child = fork();
		if (child == 0) {
			/* find_nvmm_fd() must find the child's own descriptor */
			close(keep);
			if (nvmm_init() == -1)
				err(1, "nvmm_init");
			test_maplock(0, true, true);
			_exit(0);
		}
		snooze(200000 + (i % 7) * 50000);
		kill(child, SIGKILL);
		bigtime_t start = system_time();
		int status;
		pid_t waited = 0;
		while (system_time() - start < 10000000) {
			waited = waitpid(child, &status, WNOHANG);
			if (waited == child)
				break;
			snooze(1000);
		}
		if (waited != child) {
			printf("killmap: child %d still alive 10 s after SIGKILL\n"
				"RESULT: FAIL (unkillable)\n", child);
			return 1;
		}
	}
	snooze(500000);
	printf("killmap: %d children killed\n", count);
	print_usage_delta("killmap", pages0, areas0, bytes0);
	return 0;
}


// #pragma mark - hvasize


static int
test_hvasize(void)
{
	static const uint64 kSizes[] = {
		0, 1, PAGE_SIZE - 1, PAGE_SIZE + 1,
		1ULL << 31, (1ULL << 32) + PAGE_SIZE, 1ULL << 36, 1ULL << 40,
		1ULL << 43, (1ULL << 44) + PAGE_SIZE, (uint64)-PAGE_SIZE,
	};
	struct nvmm_machine mach;

	if (nvmm_machine_create(&mach) == -1)
		err(1, "nvmm_machine_create");

	for (size_t i = 0; i < B_COUNT_OF(kSizes); i++) {
		uint64 size = kSizes[i];
		/* an address range nothing else uses */
		uintptr_t hva = 0x500000000000ULL;
		printf("hva_map size %#llx: ", (unsigned long long)size);
		fflush(stdout);
		int r = nvmm_hva_map(&mach, hva, size);
		printf("%s\n", r == 0 ? "ok" : strerror(errno));
		fflush(stdout);
		if (r == 0)
			nvmm_hva_unmap(&mach, hva, size);
	}
	nvmm_machine_destroy(&mach);
	printf("RESULT: ok (no crash)\n");
	return 0;
}


// #pragma mark - fpu


/*
 * Real mode with CR4.OSFXSR:
 *	movups xmm0, [0x1100]	; host checks guest xmm0 at the first exit
 *	out 0x10, al
 *	movups [0x1110], xmm1	; host set guest xmm1 at the first exit
 *	out 0x11, al
 *	jmp 0x1000
 */
static const uint8_t kFpuProg[] = {
	0x0f, 0x10, 0x06, 0x00, 0x11,
	0xe6, 0x10,
	0x0f, 0x11, 0x0e, 0x10, 0x11,
	0xe6, 0x11,
	0xeb, 0xf0,
};

static volatile int64 sFpuRounds;
static volatile int32 sFpuErrors;


static int
run_to_io(struct guest* g, uint16 port)
{
	while (true) {
		int r = guest_run(g);
		if (r < 0) {
			if (errno == EINTR)
				continue;
			err(1, "vcpu_run");
		}
		if (r == NVMM_VCPU_EXIT_NONE)
			continue;
		if (r != NVMM_VCPU_EXIT_IO || g->vcpu.exit->u.io.port != port)
			return -1;
		return 0;
	}
}


static void
skip_io(struct guest* g)
{
	g->vcpu.state->gprs[NVMM_X64_GPR_RIP] = g->vcpu.exit->u.io.npc;
	if (nvmm_vcpu_setstate(&g->mach, &g->vcpu, NVMM_X64_STATE_GPRS) == -1)
		err(1, "nvmm_vcpu_setstate");
}


static void*
fpu_thread(void* arg)
{
	int seconds = (int)(intptr_t)arg;
	struct guest g;
	uint32 seed = (uint32)find_thread(NULL) * 2654435761u;

	guest_init(&g, kFpuProg, sizeof(kFpuProg), false);
	if (nvmm_vcpu_getstate(&g.mach, &g.vcpu, NVMM_X64_STATE_CRS) == -1)
		err(1, "nvmm_vcpu_getstate");
	g.vcpu.state->crs[NVMM_X64_CR_CR4] |= 0x200;	/* OSFXSR */
	if (nvmm_vcpu_setstate(&g.mach, &g.vcpu, NVMM_X64_STATE_CRS) == -1)
		err(1, "nvmm_vcpu_setstate");

	bigtime_t end = system_time() + (bigtime_t)seconds * 1000000;
	while (system_time() < end) {
		uint8 in[16], out[16];
		for (int i = 0; i < 16; i++) {
			seed = seed * 1103515245 + 12345;
			in[i] = seed >> 16;
			seed = seed * 1103515245 + 12345;
			out[i] = seed >> 16;
		}
		memcpy(g.code + 0x100, in, 16);
		memset(g.code + 0x110, 0, 16);

		if (run_to_io(&g, 0x10) != 0) {
			atomic_add((int32*)&sFpuErrors, 1);
			printf("fpu: unexpected exit %#llx (gpa %#llx prot %#x)\n",
				(unsigned long long)g.vcpu.exit->reason,
				(unsigned long long)g.vcpu.exit->u.mem.gpa,
				g.vcpu.exit->u.mem.prot);
			break;
		}
		if (nvmm_vcpu_getstate(&g.mach, &g.vcpu,
				NVMM_X64_STATE_FPU | NVMM_X64_STATE_GPRS) == -1)
			err(1, "nvmm_vcpu_getstate");
		if (memcmp(g.vcpu.state->fpu.fx_xmm[0].xmm_bytes, in, 16) != 0) {
			atomic_add((int32*)&sFpuErrors, 1);
			printf("fpu: guest xmm0 differs from what it loaded\n");
		}
		memcpy(g.vcpu.state->fpu.fx_xmm[1].xmm_bytes, out, 16);
		if (nvmm_vcpu_setstate(&g.mach, &g.vcpu, NVMM_X64_STATE_FPU) == -1)
			err(1, "nvmm_vcpu_setstate");
		skip_io(&g);

		/* host FPU use between the runs */
		volatile double x = seed;
		for (int i = 0; i < 50; i++)
			x = x * 1.0000001 + 0.5;

		if (run_to_io(&g, 0x11) != 0) {
			atomic_add((int32*)&sFpuErrors, 1);
			printf("fpu: unexpected exit %#llx\n",
				(unsigned long long)g.vcpu.exit->reason);
			break;
		}
		if (memcmp(g.code + 0x110, out, 16) != 0) {
			atomic_add((int32*)&sFpuErrors, 1);
			printf("fpu: guest stored an xmm1 other than the one set\n");
		}
		if (nvmm_vcpu_getstate(&g.mach, &g.vcpu, NVMM_X64_STATE_GPRS) == -1)
			err(1, "nvmm_vcpu_getstate");
		skip_io(&g);
		atomic_add64((int64*)&sFpuRounds, 1);
		if (sFpuErrors > 20)
			break;
	}
	nvmm_machine_destroy(&g.mach);
	return NULL;
}


static int
test_fpu(int seconds, int threads)
{
	pthread_t thread[64];
	for (int i = 0; i < threads; i++)
		pthread_create(&thread[i], NULL, fpu_thread, (void*)(intptr_t)seconds);
	for (int i = 0; i < threads; i++)
		pthread_join(thread[i], NULL);
	printf("fpu: %lld rounds in %d guests, %d mismatches\nRESULT: %s\n",
		(long long)sFpuRounds, threads, (int)sFpuErrors,
		sFpuErrors == 0 && sFpuRounds > 0 ? "ok" : "FAIL");
	return sFpuErrors != 0;
}


// #pragma mark - cpuid


/*
 *	mov eax, 0xd ; xor ecx, ecx ; cpuid ; out 0x12, al ; jmp $
 *	Leaf 0xd sub-leaf 0: NVMM reports the guest's XCR0 mask in eax, or
 *	passes the host's values through when that mask is 0 (no XSAVE).
 */
static const uint8_t kCpuidProg[] = {
	0x66, 0xb8, 0x0d, 0x00, 0x00, 0x00,
	0x66, 0x31, 0xc9,
	0x0f, 0xa2,
	0xe6, 0x12,
	0xeb, 0xfe,
};


static int
test_cpuid(void)
{
	struct guest g;
	guest_init(&g, kCpuidProg, sizeof(kCpuidProg), false);
	if (run_to_io(&g, 0x12) != 0)
		errx(1, "cpuid: unexpected exit %#llx",
			(unsigned long long)g.vcpu.exit->reason);
	if (nvmm_vcpu_getstate(&g.mach, &g.vcpu, NVMM_X64_STATE_GPRS) == -1)
		err(1, "nvmm_vcpu_getstate");
	printf("cpuid: guest leaf 0xd.0 eax %#llx\n",
		(unsigned long long)g.vcpu.state->gprs[NVMM_X64_GPR_RAX]);
	nvmm_machine_destroy(&g.mach);
	return 0;
}


// #pragma mark - exitbench


/*
 *	out 0x10, al ; jmp $-2   (every iteration is an I/O exit to the host)
 */
static const uint8_t kExitProg[] = { 0xe6, 0x10, 0xeb, 0xfc };


static int
test_exitbench(int seconds)
{
	struct guest g;
	guest_init(&g, kExitProg, sizeof(kExitProg), false);

	int64 exits = 0, other = 0;
	bigtime_t start = system_time();
	bigtime_t end = start + (bigtime_t)seconds * 1000000;
	while (system_time() < end) {
		for (int i = 0; i < 1000; i++) {
			int r = guest_run(&g);
			if (r < 0 && errno != EINTR)
				err(1, "vcpu_run");
			if (r == NVMM_VCPU_EXIT_IO) {
				/* the guest's jmp goes back to the out, no need to skip */
				exits++;
			} else
				other++;
		}
	}
	bigtime_t took = system_time() - start;
	printf("exitbench: %lld I/O exits in %.2f s: %.0f exits/s, %.2f us per"
		" round trip (%lld other exits)\n", (long long)exits, took / 1e6,
		exits / (took / 1e6), (double)took / exits, (long long)other);
	nvmm_machine_destroy(&g.mach);
	return 0;
}


// #pragma mark - mmiobench


/*
 *	mov ax, 0xa000 ; mov ds, ax
 *	l: mov al, [0] ; jmp l   (GPA 0xa0000 has no memory: every read exits)
 */
static const uint8_t kMmioProg[] = {
	0xb8, 0x00, 0xa0,
	0x8e, 0xd8,
	0xa0, 0x00, 0x00,
	0xeb, 0xfb,
};


static int
test_mmiobench(int seconds)
{
	struct guest g;
	guest_init(&g, kMmioProg, sizeof(kMmioProg), false);

	int64 exits = 0, other = 0;
	bigtime_t start = system_time();
	bigtime_t end = start + (bigtime_t)seconds * 1000000;
	while (system_time() < end) {
		for (int i = 0; i < 1000; i++) {
			int r = guest_run(&g);
			if (r < 0 && errno != EINTR)
				err(1, "vcpu_run");
			if (r != NVMM_VCPU_EXIT_MEMORY) {
				other++;
				continue;
			}
			if (g.vcpu.exit->u.mem.gpa != 0xa0000)
				errx(1, "mmiobench: exit at GPA %#llx",
					(unsigned long long)g.vcpu.exit->u.mem.gpa);
			/* the EPT exit provides the GPRs: no ioctl */
			if (nvmm_vcpu_getstate(&g.mach, &g.vcpu, NVMM_X64_STATE_GPRS)
					== -1)
				err(1, "nvmm_vcpu_getstate");
			g.vcpu.state->gprs[NVMM_X64_GPR_RIP] += 3;
			if (nvmm_vcpu_setstate(&g.mach, &g.vcpu, NVMM_X64_STATE_GPRS)
					== -1)
				err(1, "nvmm_vcpu_setstate");
			exits++;
		}
	}
	bigtime_t took = system_time() - start;
	printf("mmiobench: %lld MMIO exits in %.2f s: %.0f exits/s, %.2f us per"
		" round trip (%lld other exits)\n", (long long)exits, took / 1e6,
		exits / (took / 1e6), (double)took / exits, (long long)other);
	nvmm_machine_destroy(&g.mach);
	return 0;
}


// #pragma mark - touchbench


/*
 *	kToucher, with "out 0x10, al" in place of "inc al": one pass over the
 *	128 pages at 0x10000-0x8ffff, then an I/O exit.
 */
static const uint8_t kTouchPass[] = {
	0xbb, 0x00, 0x10,
	0x8e, 0xc3,
	0x26, 0xa2, 0x00, 0x00,
	0x81, 0xc3, 0x00, 0x01,
	0x81, 0xfb, 0x00, 0x90,
	0x72, 0xf0,
	0xe6, 0x10,
	0xeb, 0xe9,
};


static int
test_touchbench(int rounds)
{
	struct guest g;
	guest_init(&g, kTouchPass, sizeof(kTouchPass), false);

	const int pages = RAM_SIZE / PAGE_SIZE;
	bigtime_t inGuest = 0, remap = 0;
	int64 memExits = 0;
	for (int round = 0; round < rounds; round++) {
		bigtime_t t0 = system_time();
		uint8_t* ram = mmap(NULL, RAM_SIZE, PROT_READ | PROT_WRITE,
			MAP_ANON | MAP_PRIVATE, -1, 0);
		if (ram == MAP_FAILED)
			err(1, "mmap");
		if (nvmm_hva_map(&g.mach, (uintptr_t)ram, RAM_SIZE) == -1)
			err(1, "nvmm_hva_map");
		if (nvmm_gpa_map(&g.mach, (uintptr_t)ram, RAM_GPA, RAM_SIZE,
				PROT_READ | PROT_WRITE) == -1)
			err(1, "nvmm_gpa_map");
		if (nvmm_vcpu_getstate(&g.mach, &g.vcpu, NVMM_X64_STATE_GPRS) == -1)
			err(1, "nvmm_vcpu_getstate");
		g.vcpu.state->gprs[NVMM_X64_GPR_RIP] = CODE_GPA;
		if (nvmm_vcpu_setstate(&g.mach, &g.vcpu, NVMM_X64_STATE_GPRS) == -1)
			err(1, "nvmm_vcpu_setstate");

		bigtime_t t1 = system_time();
		while (true) {
			int r = guest_run(&g);
			if (r < 0 && errno != EINTR)
				err(1, "vcpu_run");
			if (r == NVMM_VCPU_EXIT_IO)
				break;
			if (r == NVMM_VCPU_EXIT_MEMORY)
				memExits++;
		}
		bigtime_t t2 = system_time();

		if (nvmm_gpa_unmap(&g.mach, (uintptr_t)ram, RAM_GPA, RAM_SIZE) == -1)
			err(1, "nvmm_gpa_unmap");
		if (nvmm_hva_unmap(&g.mach, (uintptr_t)ram, RAM_SIZE) == -1)
			err(1, "nvmm_hva_unmap");
		munmap(ram, RAM_SIZE);
		bigtime_t t3 = system_time();

		inGuest += t2 - t1;
		remap += (t1 - t0) + (t3 - t2);
	}
	printf("touchbench: %d rounds of %d fresh pages: %.3f us per page in the"
		" guest, %.1f us per round to map and unmap (%lld memory exits)\n",
		rounds, pages, (double)inGuest / ((int64)rounds * pages),
		(double)remap / rounds, (long long)memExits);
	nvmm_machine_destroy(&g.mach);
	return 0;
}


// #pragma mark - kickrace


/*
 *	mov bx, 0x1000 ; mov es, bx ; xor cx, cx
 *	l: mov ax, es:[0] ; cmp ax, cx ; je l
 *	   mov cx, ax ; out 0x10, ax ; jmp l
 *	Spins in the guest while the word at GPA 0x10000 stays the same, and
 *	reports each new value with an I/O exit.
 */
static const uint8_t kKickProg[] = {
	0xbb, 0x00, 0x10,
	0x8e, 0xc3,
	0x31, 0xc9,
	0x26, 0xa1, 0x00, 0x00,
	0x39, 0xc8,
	0x74, 0xf8,
	0x89, 0xc1,
	0xe7, 0x10,
	0xeb, 0xf2,
};

#define KICK_MAX_VCPUS	8
#define KICK_LATE_US	500

struct kick_vcpu {
	struct guest*		g;
	struct nvmm_vcpu	vcpu;
	int					id;
	volatile int32		seen;		/* newest tag reported */
	int64				reports;
	int64				regressions;	/* tag older than one seen before */
};

static volatile int32 sKickTag;		/* tag of the current mapping */


static void*
kick_vcpu_thread(void* arg)
{
	struct kick_vcpu* k = arg;
	struct nvmm_machine* mach = &k->g->mach;
	while (!sStop) {
		if (nvmm_vcpu_run(mach, &k->vcpu) == -1) {
			if (errno == EINTR)
				continue;
			sRunError = errno;
			break;
		}
		struct nvmm_vcpu_exit* exit = k->vcpu.exit;
		if (exit->reason != NVMM_VCPU_EXIT_IO)
			continue;	/* EPT fault while unmapped, interrupt: run again */
		if (nvmm_vcpu_getstate(mach, &k->vcpu, NVMM_X64_STATE_GPRS) == -1)
			err(1, "nvmm_vcpu_getstate");
		int32 tag = (int32)(k->vcpu.state->gprs[NVMM_X64_GPR_RAX] & 0xffff);
		k->vcpu.state->gprs[NVMM_X64_GPR_RIP] = exit->u.io.npc;
		if (nvmm_vcpu_setstate(mach, &k->vcpu, NVMM_X64_STATE_GPRS) == -1)
			err(1, "nvmm_vcpu_setstate");
		k->reports++;
		/* tags wrap at 16 bits; compare the difference */
		if ((int16)(tag - k->seen) < 0)
			k->regressions++;
		else
			k->seen = tag;
	}
	return NULL;
}


static int
test_kickrace(int seconds, int vcpus)
{
	if (vcpus < 1 || vcpus > KICK_MAX_VCPUS)
		errx(1, "kickrace: 1 to %d vCPUs", KICK_MAX_VCPUS);
	/* the vCPU threads and the remapping thread each need a CPU of their
	   own, or the latencies measure the scheduler */
	system_info info;
	get_system_info(&info);
	if (vcpus >= (int)info.cpu_count)
		errx(1, "kickrace: at most %d vCPUs on %d CPUs",
			(int)info.cpu_count - 1, (int)info.cpu_count);

	struct guest g;
	guest_init(&g, kKickProg, sizeof(kKickProg), false);

	uint8_t* pages[2];
	for (int i = 0; i < 2; i++) {
		pages[i] = mmap(NULL, PAGE_SIZE, PROT_READ | PROT_WRITE,
			MAP_ANON | MAP_PRIVATE, -1, 0);
		if (pages[i] == MAP_FAILED)
			err(1, "mmap");
		memset(pages[i], 0, PAGE_SIZE);
		if (nvmm_hva_map(&g.mach, (uintptr_t)pages[i], PAGE_SIZE) == -1)
			err(1, "nvmm_hva_map");
	}
	int current = 0;
	sKickTag = 1;
	*(volatile uint16_t*)pages[current] = 1;
	if (nvmm_gpa_map(&g.mach, (uintptr_t)pages[current], RAM_GPA, PAGE_SIZE,
			PROT_READ | PROT_WRITE) == -1)
		err(1, "nvmm_gpa_map");

	struct kick_vcpu k[KICK_MAX_VCPUS];
	pthread_t threads[KICK_MAX_VCPUS];
	memset(k, 0, sizeof(k));
	for (int i = 0; i < vcpus; i++) {
		k[i].g = &g;
		k[i].id = i;
		if (i == 0)
			k[i].vcpu = g.vcpu;
		else {
			if (nvmm_vcpu_create(&g.mach, i, &k[i].vcpu) == -1)
				err(1, "nvmm_vcpu_create");
			if (nvmm_vcpu_getstate(&g.mach, &k[i].vcpu, NVMM_X64_STATE_ALL)
					== -1)
				err(1, "nvmm_vcpu_getstate");
			struct nvmm_x64_state* state = k[i].vcpu.state;
			state->segs[NVMM_X64_SEG_CS].selector = 0;
			state->segs[NVMM_X64_SEG_CS].base = 0;
			state->gprs[NVMM_X64_GPR_RIP] = CODE_GPA;
			if (nvmm_vcpu_setstate(&g.mach, &k[i].vcpu, NVMM_X64_STATE_ALL)
					== -1)
				err(1, "nvmm_vcpu_setstate");
		}
		pthread_create(&threads[i], NULL, kick_vcpu_thread, &k[i]);
	}

	/* let every vCPU report tag 1 */
	snooze(100000);

	int64 remaps = 0, late = 0, missing = 0;
	bigtime_t worst = 0, total = 0;
	bigtime_t end = system_time() + (bigtime_t)seconds * 1000000;
	while (system_time() < end && sRunError == 0) {
		int next = 1 - current;
		int32 tag = sKickTag + 1;
		*(volatile uint16_t*)pages[next] = (uint16_t)tag;
		if (nvmm_gpa_unmap(&g.mach, (uintptr_t)pages[current], RAM_GPA,
				PAGE_SIZE) == -1)
			err(1, "nvmm_gpa_unmap");
		if (nvmm_gpa_map(&g.mach, (uintptr_t)pages[next], RAM_GPA, PAGE_SIZE,
				PROT_READ | PROT_WRITE) == -1)
			err(1, "nvmm_gpa_map");
		bigtime_t done = system_time();
		atomic_set(&sKickTag, tag);
		current = next;
		remaps++;

		/* every vCPU should report the new tag within microseconds */
		bigtime_t slowest = 0;
		for (int i = 0; i < vcpus; i++) {
			while ((int16)(k[i].seen - (tag & 0xffff)) < 0
				&& system_time() - done < 50000 && sRunError == 0)
				;
			bigtime_t took = system_time() - done;
			if ((int16)(k[i].seen - (tag & 0xffff)) < 0)
				missing++;
			if (took > slowest)
				slowest = took;
		}
		total += slowest;
		if (slowest > worst)
			worst = slowest;
		if (slowest > KICK_LATE_US)
			late++;
		snooze(200 + remaps % 300);
	}

	/* change the word once more, so every vCPU exits and sees sStop */
	sStop = true;
	__sync_synchronize();
	*(volatile uint16_t*)pages[current] = (uint16_t)(sKickTag + 1);
	int64 reports = 0, regressions = 0;
	for (int i = 0; i < vcpus; i++) {
		pthread_join(threads[i], NULL);
		reports += k[i].reports;
		regressions += k[i].regressions;
	}
	if (sRunError != 0)
		errx(1, "vcpu_run: %s", strerror(sRunError));

	printf("kickrace: %d vCPUs, %lld remaps, %lld reports: all vCPUs saw the"
		" new tag after %.1f us mean, %lld us worst; %lld remaps over %d us,"
		" %lld never seen within 50 ms; %lld regressions\n",
		vcpus, (long long)remaps, (long long)reports,
		remaps ? (double)total / remaps : 0.0, (long long)worst,
		(long long)late, KICK_LATE_US, (long long)missing,
		(long long)regressions);
	/* without kicks a vCPU sees the change at its next timer exit, ms later:
	   then nearly every remap is late; with them a few percent are */
	bool ok = regressions == 0 && missing == 0 && late * 5 <= remaps;
	printf("RESULT: %s\n", ok ? "ok" : "FAIL");
	nvmm_machine_destroy(&g.mach);
	return ok ? 0 : 1;
}


int
main(int argc, char** argv)
{
	if (argc < 2) {
		fprintf(stderr, "usage: %s sig|kill|maplock|close|life|killmap|"
			"hvasize [args]\n", argv[0]);
		return 2;
	}
	setvbuf(stdout, NULL, _IOLBF, 0);
	if (strcmp(argv[1], "kill") != 0 && strcmp(argv[1], "killmap") != 0
		&& strcmp(argv[1], "usage") != 0
		&& nvmm_init() == -1)
		err(1, "nvmm_init");

	if (strcmp(argv[1], "usage") == 0) {
		int64 pages, bytes;
		int32 areas;
		kernel_usage(&pages, &areas, &bytes);
		printf("used pages %lld, kernel areas %d, kernel area RAM %lld KB\n",
			(long long)pages, (int)areas, (long long)(bytes / 1024));
		return 0;
	}

	int a1 = argc > 2 ? atoi(argv[2]) : 0;
	int a2 = argc > 3 ? atoi(argv[3]) : 0;
	const char* t = argv[1];
	if (strcmp(t, "sig") == 0)
		return test_sig(a1 ? a1 : 50);
	if (strcmp(t, "kill") == 0)
		return test_kill(a1 ? a1 : 20);
	if (strcmp(t, "maplock") == 0)
		return test_maplock(a1 ? a1 : 60, false, false);
	if (strcmp(t, "maplock2") == 0)
		return test_maplock(a1 ? a1 : 60, false, true);
	if (strcmp(t, "close") == 0)
		return test_close();
	if (strcmp(t, "life") == 0)
		return test_life(a1 ? a1 : 30, a2 ? a2 : 4);
	if (strcmp(t, "killmap") == 0)
		return test_killmap(a1 ? a1 : 50);
	if (strcmp(t, "fpu") == 0)
		return test_fpu(a1 ? a1 : 20, a2 ? a2 : 2);
	if (strcmp(t, "cpuid") == 0)
		return test_cpuid();
	if (strcmp(t, "exitbench") == 0)
		return test_exitbench(a1 ? a1 : 10);
	if (strcmp(t, "mmiobench") == 0)
		return test_mmiobench(a1 ? a1 : 10);
	if (strcmp(t, "touchbench") == 0)
		return test_touchbench(a1 ? a1 : 2000);
	if (strcmp(t, "kickrace") == 0)
		return test_kickrace(a1 ? a1 : 30, a2 ? a2 : 4);
	if (strcmp(t, "hvasize") == 0)
		return test_hvasize();
	fprintf(stderr, "unknown test %s\n", t);
	return 2;
}
