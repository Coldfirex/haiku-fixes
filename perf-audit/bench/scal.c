/*
 * scal: per-operation scaling microbenchmark. Every worker uses its own
 * private objects, so a drop in per-worker rate as workers are added points
 * at shared (global) locks in the kernel or libroot.
 *
 * usage: scal [-p] [-t seconds] [-n "1 2 4 8"] [test ...]
 *   -p  workers are processes (fork) instead of threads
 */
#include <OS.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>

static const char* sBase = "/boot/home/scaltmp";
static volatile int sStop;
static double sSeconds = 2.0;

typedef struct {
	int id;
	long ops;
	int fds[4];
	void* p;
	char path[256];
	char path2[256];
	sem_id sems[2];
	port_id port;
	pthread_mutex_t m;
	pthread_cond_t c;
	volatile int turn;
} __attribute__((aligned(256))) worker_t;

typedef struct test {
	const char* name;
	void (*setup)(worker_t*);
	int (*op)(worker_t*);		/* one operation, returns 0 ok */
	void (*teardown)(worker_t*);
	int pairs;				/* test runs 2 threads per worker */
} test_t;

/* ---- operations ---- */
static int op_syscall(worker_t* w) { is_computer_on(); return 0; }
static int op_getthr(worker_t* w)
{ thread_info i; return get_thread_info(find_thread(NULL), &i) == B_OK ? 0 : 1; }

static void su_file(worker_t* w)
{
	snprintf(w->path, sizeof(w->path), "%s/w%d", sBase, w->id);
	mkdir(w->path, 0755);
	snprintf(w->path2, sizeof(w->path2), "%s/w%d/f", sBase, w->id);
	int fd = open(w->path2, O_CREAT | O_RDWR | O_TRUNC, 0644);
	char buf[65536]; memset(buf, 'x', sizeof(buf));
	write(fd, buf, sizeof(buf));
	close(fd);
	w->fds[0] = open(w->path2, O_RDONLY);
}
static void td_file(worker_t* w) { close(w->fds[0]); }
static int op_openclose(worker_t* w)
{ int fd = open(w->path2, O_RDONLY); if (fd < 0) return 1; close(fd); return 0; }
static int op_stat(worker_t* w) { struct stat st; return stat(w->path2, &st); }
static int op_statshared(worker_t* w)
{ struct stat st; return stat("/boot/system/lib/libroot.so", &st); }
static int op_statdeep(worker_t* w)
{
	struct stat st;
	return stat("/boot/system/develop/headers/os/interface/View.h", &st);
}
static int op_fstat(worker_t* w) { struct stat st; return fstat(w->fds[0], &st); }
static int op_pread(worker_t* w)
{ char b[4096]; return pread(w->fds[0], b, sizeof(b), (w->ops & 15) * 4096) == 4096 ? 0 : 1; }
static int op_preadshared(worker_t* w)
{ char b[4096]; return pread(w->fds[1], b, sizeof(b), (w->ops & 15) * 4096) == 4096 ? 0 : 1; }
static void su_shared(worker_t* w)
{ su_file(w); w->fds[1] = open("/boot/home/scaltmp/shared", O_RDONLY); }
static void td_shared(worker_t* w) { close(w->fds[0]); close(w->fds[1]); }
static int op_dupclose(worker_t* w)
{ int fd = dup(w->fds[0]); if (fd < 0) return 1; close(fd); return 0; }
static int op_createunlink(worker_t* w)
{
	char p[300]; snprintf(p, sizeof(p), "%s/c", w->path);
	int fd = open(p, O_CREAT | O_WRONLY, 0644); if (fd < 0) return 1;
	close(fd); return unlink(p);
}
static int op_readdir(worker_t* w)
{
	DIR* d = opendir("/boot/system/lib"); if (d == NULL) return 1;
	while (readdir(d) != NULL) ;
	closedir(d); return 0;
}
static int op_mmap(worker_t* w)
{
	void* p = mmap(NULL, 65536, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANON, -1, 0);
	if (p == MAP_FAILED) return 1;
	munmap(p, 65536); return 0;
}
static int op_fault(worker_t* w)
{
	/* 16 page faults + area create/delete */
	char* p = mmap(NULL, 65536, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANON, -1, 0);
	if (p == MAP_FAILED) return 1;
	for (int i = 0; i < 65536; i += 4096) p[i] = 1;
	munmap(p, 65536); return 0;
}
static int op_area(worker_t* w)
{
	void* a; area_id id = create_area("s", &a, B_ANY_ADDRESS, 16384, B_NO_LOCK,
		B_READ_AREA | B_WRITE_AREA);
	if (id < 0) return 1; delete_area(id); return 0;
}
static int op_sem(worker_t* w)
{ sem_id s = create_sem(0, "s"); if (s < 0) return 1; delete_sem(s); return 0; }
static int op_semop(worker_t* w)
{ release_sem_etc(w->sems[0], 1, B_DO_NOT_RESCHEDULE); return acquire_sem(w->sems[0]); }
static void su_sem(worker_t* w) { w->sems[0] = create_sem(0, "s"); }
static void td_sem(worker_t* w) { delete_sem(w->sems[0]); }
static int op_port(worker_t* w)
{ port_id p = create_port(4, "p"); if (p < 0) return 1; delete_port(p); return 0; }
static void su_port(worker_t* w) { w->port = create_port(4, "p"); }
static void td_port(worker_t* w) { delete_port(w->port); }
static int op_portrw(worker_t* w)
{
	char b[64]; int32 code;
	if (write_port(w->port, 1, b, sizeof(b)) != B_OK) return 1;
	return read_port(w->port, &code, b, sizeof(b)) < 0;
}
static void su_pipe(worker_t* w) { pipe(w->fds); }
static void td_pipe(worker_t* w) { close(w->fds[0]); close(w->fds[1]); }
static int op_pipe(worker_t* w)
{ char c = 1; write(w->fds[1], &c, 1); return read(w->fds[0], &c, 1) != 1; }
static int op_socket(worker_t* w)
{ int s = socket(AF_INET, SOCK_DGRAM, 0); if (s < 0) return 1; close(s); return 0; }
static int op_tcpsocket(worker_t* w)
{ int s = socket(AF_INET, SOCK_STREAM, 0); if (s < 0) return 1; close(s); return 0; }
static void su_udp(worker_t* w)
{
	struct sockaddr_in a; socklen_t l = sizeof(a);
	w->fds[0] = socket(AF_INET, SOCK_DGRAM, 0);
	memset(&a, 0, sizeof(a)); a.sin_family = AF_INET;
	a.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
	bind(w->fds[0], (struct sockaddr*)&a, sizeof(a));
	getsockname(w->fds[0], (struct sockaddr*)&a, &l);
	connect(w->fds[0], (struct sockaddr*)&a, sizeof(a));
}
static void td_udp(worker_t* w) { close(w->fds[0]); }
static int op_udp(worker_t* w)
{
	char b[64];
	if (send(w->fds[0], b, sizeof(b), 0) != sizeof(b)) return 1;
	return recv(w->fds[0], b, sizeof(b), 0) != sizeof(b);
}
static void su_unix(worker_t* w) { socketpair(AF_UNIX, SOCK_STREAM, 0, w->fds); }
static int op_unix(worker_t* w)
{ char b[64]; write(w->fds[0], b, 64); return read(w->fds[1], b, 64) != 64; }
static void* thr_nop(void* a) { return NULL; }
static int op_thread(worker_t* w)
{
	pthread_t t; if (pthread_create(&t, NULL, thr_nop, NULL) != 0) return 1;
	return pthread_join(t, NULL);
}
static int op_fork(worker_t* w)
{
	pid_t p = fork(); if (p < 0) return 1;
	if (p == 0) _exit(0);
	int st; waitpid(p, &st, 0); return 0;
}
static int op_spawn(worker_t* w)
{
	pid_t p = fork(); if (p < 0) return 1;
	if (p == 0) { execl("/bin/true", "true", (char*)NULL); _exit(1); }
	int st; waitpid(p, &st, 0); return 0;
}
static int op_mutex(worker_t* w)
{ pthread_mutex_lock(&w->m); pthread_mutex_unlock(&w->m); return 0; }
static void su_mutex(worker_t* w) { pthread_mutex_init(&w->m, NULL); pthread_cond_init(&w->c, NULL); }
static int op_clock(worker_t* w) { struct timespec t; return clock_gettime(CLOCK_MONOTONIC, &t); }

/* pair tests: the worker thread pings a partner thread, partner pongs */
static void* partner_sem(void* a)
{
	worker_t* w = a;
	while (acquire_sem(w->sems[0]) == B_OK) release_sem(w->sems[1]);
	return NULL;
}
static void su_pairsem(worker_t* w) { w->sems[0] = create_sem(0, "a"); w->sems[1] = create_sem(0, "b"); }
static void td_pairsem(worker_t* w) { delete_sem(w->sems[0]); delete_sem(w->sems[1]); }
static int op_pairsem(worker_t* w) { release_sem(w->sems[0]); return acquire_sem(w->sems[1]); }

static void* partner_cond(void* a)
{
	worker_t* w = a;
	pthread_mutex_lock(&w->m);
	for (;;) {
		while (w->turn == 0) pthread_cond_wait(&w->c, &w->m);
		if (w->turn < 0) break;
		w->turn = 0; pthread_cond_broadcast(&w->c);
	}
	pthread_mutex_unlock(&w->m);
	return NULL;
}
static int op_paircond(worker_t* w)
{
	pthread_mutex_lock(&w->m);
	w->turn = 1; pthread_cond_broadcast(&w->c);
	while (w->turn != 0) pthread_cond_wait(&w->c, &w->m);
	pthread_mutex_unlock(&w->m);
	return 0;
}

static test_t sTests[] = {
	{ "syscall", NULL, op_syscall, NULL },
	{ "clock", NULL, op_clock, NULL },
	{ "mutex", su_mutex, op_mutex, NULL },
	{ "get_thread_info", NULL, op_getthr, NULL },
	{ "open_close", su_file, op_openclose, td_file },
	{ "stat", su_file, op_stat, td_file },
	{ "stat_shared", NULL, op_statshared, NULL },
	{ "stat_deep", NULL, op_statdeep, NULL },
	{ "fstat", su_file, op_fstat, td_file },
	{ "pread_own", su_file, op_pread, td_file },
	{ "pread_shared", su_shared, op_preadshared, td_shared },
	{ "dup_close", su_file, op_dupclose, td_file },
	{ "create_unlink", su_file, op_createunlink, td_file },
	{ "readdir", NULL, op_readdir, NULL },
	{ "mmap_munmap", NULL, op_mmap, NULL },
	{ "fault16", NULL, op_fault, NULL },
	{ "area", NULL, op_area, NULL },
	{ "sem_create", NULL, op_sem, NULL },
	{ "sem_op", su_sem, op_semop, td_sem },
	{ "port_create", NULL, op_port, NULL },
	{ "port_rw", su_port, op_portrw, td_port },
	{ "pipe_rw", su_pipe, op_pipe, td_pipe },
	{ "unix_rw", su_unix, op_unix, td_pipe },
	{ "udp_socket", NULL, op_socket, NULL },
	{ "tcp_socket", NULL, op_tcpsocket, NULL },
	{ "udp_rw", su_udp, op_udp, td_udp },
	{ "thread", NULL, op_thread, NULL },
	{ "fork", NULL, op_fork, NULL },
	{ "fork_exec", NULL, op_spawn, NULL },
	{ "pair_sem", su_pairsem, op_pairsem, td_pairsem, 1 },
	{ "pair_cond", su_mutex, op_paircond, NULL, 2 },
};

static test_t* sTest;
static pthread_barrier_t sBarrier;

static void* worker_main(void* arg)
{
	worker_t* w = arg;
	pthread_t partner;
	if (sTest->setup) sTest->setup(w);
	if (sTest->pairs == 1) pthread_create(&partner, NULL, partner_sem, w);
	if (sTest->pairs == 2) pthread_create(&partner, NULL, partner_cond, w);
	pthread_barrier_wait(&sBarrier);
	long n = 0; int err = 0;
	while (!sStop) {
		for (int i = 0; i < 16; i++) { w->ops = n; err |= sTest->op(w); n++; }
	}
	w->ops = n;
	if (err) fprintf(stderr, "%s: worker %d had errors (%s)\n", sTest->name, w->id, strerror(errno));
	if (sTest->pairs == 1) { delete_sem(w->sems[0]); pthread_join(partner, NULL); delete_sem(w->sems[1]); w->sems[0] = w->sems[1] = -1; }
	else if (sTest->pairs == 2) {
		pthread_mutex_lock(&w->m); w->turn = -1; pthread_cond_broadcast(&w->c);
		pthread_mutex_unlock(&w->m); pthread_join(partner, NULL);
	} else if (sTest->teardown) sTest->teardown(w);
	return NULL;
}

/* threads mode */
static double run_threads(int n)
{
	worker_t* ws = aligned_alloc(256, n * sizeof(worker_t)); memset(ws, 0, n * sizeof(worker_t));
	pthread_t* ts = calloc(n, sizeof(pthread_t));
	sStop = 0;
	pthread_barrier_init(&sBarrier, NULL, n + 1);
	for (int i = 0; i < n; i++) { ws[i].id = i; pthread_create(&ts[i], NULL, worker_main, &ws[i]); }
	pthread_barrier_wait(&sBarrier);
	bigtime_t t0 = system_time();
	snooze((bigtime_t)(sSeconds * 1e6));
	sStop = 1;
	bigtime_t t1 = system_time();
	long total = 0;
	for (int i = 0; i < n; i++) { pthread_join(ts[i], NULL); total += ws[i].ops; }
	free(ws); free(ts);
	pthread_barrier_destroy(&sBarrier);
	return total / ((t1 - t0) / 1e6);
}

/* process mode: each child runs one worker and reports its op count */
static double run_procs(int n)
{
	int pfd[2]; pipe(pfd);
	int go[2]; pipe(go);
	pid_t* ps = calloc(n, sizeof(pid_t));
	for (int i = 0; i < n; i++) {
		ps[i] = fork();
		if (ps[i] == 0) {
			worker_t w; memset(&w, 0, sizeof(w)); w.id = 100 + i;
			close(pfd[0]); close(go[1]);
			pthread_barrier_init(&sBarrier, NULL, 1);
			sStop = 0;
			/* worker_main waits on a barrier of 1; synchronise with parent via go pipe */
			pthread_t t;
			char c; read(go[0], &c, 1);
			bigtime_t end = system_time() + (bigtime_t)(sSeconds * 1e6);
			pthread_create(&t, NULL, worker_main, &w);
			snooze_until(end, B_SYSTEM_TIMEBASE);
			sStop = 1;
			pthread_join(t, NULL);
			write(pfd[1], &w.ops, sizeof(long));
			_exit(0);
		}
	}
	close(pfd[1]); close(go[0]);
	snooze(200000);
	char c[64] = {0}; write(go[1], c, n);
	long total = 0;
	for (int i = 0; i < n; i++) { long v = 0; read(pfd[0], &v, sizeof(v)); total += v; }
	for (int i = 0; i < n; i++) { int st; waitpid(ps[i], &st, 0); }
	close(pfd[0]); close(go[1]); free(ps);
	return total / sSeconds;
}

int main(int argc, char** argv)
{
	int procs = 0; int counts[16] = { 1, 2, 4, 8 }; int ncounts = 4;
	int a = 1;
	for (; a < argc && argv[a][0] == '-'; a++) {
		if (!strcmp(argv[a], "-p")) procs = 1;
		else if (!strcmp(argv[a], "-t")) sSeconds = atof(argv[++a]);
		else if (!strcmp(argv[a], "-n")) {
			ncounts = 0; char* s = strdup(argv[++a]);
			for (char* t = strtok(s, " ,"); t && ncounts < 16; t = strtok(NULL, " ,")) counts[ncounts++] = atoi(t);
		}
	}
	mkdir(sBase, 0755);
	{
		char sp[300]; snprintf(sp, sizeof(sp), "%s/shared", sBase);
		int fd = open(sp, O_CREAT | O_RDWR | O_TRUNC, 0644);
		char buf[65536]; memset(buf, 'y', sizeof(buf)); write(fd, buf, sizeof(buf)); close(fd);
	}
	system_info si; get_system_info(&si);
	printf("# scal %s, %d cpus, %.1fs per point; columns: N  total ops/s  per-worker  efficiency(per-worker vs N=1)\n",
		procs ? "processes" : "threads", (int)si.cpu_count, sSeconds);
	for (size_t t = 0; t < sizeof(sTests) / sizeof(sTests[0]); t++) {
		if (a < argc) {
			int want = 0;
			for (int k = a; k < argc; k++) if (!strcmp(argv[k], sTests[t].name)) want = 1;
			if (!want) continue;
		}
		sTest = &sTests[t];
		double base = 0;
		printf("%-16s", sTest->name);
		for (int c = 0; c < ncounts; c++) {
			int n = counts[c];
			double r = procs ? run_procs(n) : run_threads(n);
			if (c == 0) base = r / n;
			printf("  N=%d %10.0f %9.0f %4.0f%%", n, r, r / n, 100.0 * (r / n) / base);
			fflush(stdout);
		}
		printf("\n");
	}
	return 0;
}
