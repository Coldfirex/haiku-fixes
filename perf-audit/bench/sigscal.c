/* sigscal: per-thread signal costs, N threads or N processes for 3 s.
   modes: k = pthread_kill(self, SIGUSR1) with a handler,
          m = sigprocmask block/unblock pair (no signal),
          a = sigaction(SIGUSR2) read+write (team-wide signal table). Prints total ops/s. */
#include <pthread.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>
#include <OS.h>
static char sMode; static volatile int sStop;
static void h(int s) { (void)s; }
static long work(void)
{
	long n = 0; sigset_t set; sigemptyset(&set); sigaddset(&set, SIGUSR2);
	struct sigaction sa; memset(&sa, 0, sizeof(sa)); sa.sa_handler = h;
	while (!sStop) {
		if (sMode == 'k') pthread_kill(pthread_self(), SIGUSR1);
		else if (sMode == 'm') { sigprocmask(SIG_BLOCK, &set, NULL); sigprocmask(SIG_UNBLOCK, &set, NULL); }
		else { struct sigaction old; sigaction(SIGUSR2, &sa, &old); }
		n++;
	}
	return n;
}
static void* t(void* a) { *(long*)a = work(); return NULL; }
int main(int argc, char** argv)
{
	int n = atoi(argv[1]); sMode = argv[2][0]; int procs = argc > 3;
	signal(SIGUSR1, h);
	long cnt[64] = { 0 }; long total = 0;
	if (!procs) {
		pthread_t th[64];
		for (int i = 0; i < n; i++) pthread_create(&th[i], NULL, t, &cnt[i]);
		sleep(3); sStop = 1;
		for (int i = 0; i < n; i++) { pthread_join(th[i], NULL); total += cnt[i]; }
	} else {
		int fd[2]; pipe(fd);
		for (int i = 0; i < n; i++) if (fork() == 0) { alarm(3); signal(SIGALRM, h); /* stop via flag */
			struct sigaction s2; memset(&s2, 0, sizeof(s2)); s2.sa_handler = h; sigaction(SIGALRM, &s2, NULL);
			bigtime_t end = system_time() + 3000000; long c = 0;
			while (system_time() < end) { sStop = 0; /* one op */ 
				if (sMode == 'k') pthread_kill(pthread_self(), SIGUSR1);
				else if (sMode == 'm') { sigset_t set; sigemptyset(&set); sigaddset(&set, SIGUSR2); sigprocmask(SIG_BLOCK, &set, NULL); sigprocmask(SIG_UNBLOCK, &set, NULL); }
				else { struct sigaction o; sigaction(SIGUSR2, &s2, &o); }
				c++; }
			write(fd[1], &c, sizeof(c)); _exit(0); }
		for (int i = 0; i < n; i++) { long c; read(fd[0], &c, sizeof(c)); total += c; wait(NULL); }
	}
	printf("sigscal %c %s %d: %.0f ops/s\n", sMode, procs ? "procs" : "threads", n, total / 3.0);
	return 0;
}
