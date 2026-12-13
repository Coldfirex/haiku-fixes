/* rawclose: a thread blocks in recv() on a raw socket (IPv4 or IPv6) while
   another closes it after 0-200 us; recv() must return. Rounds per family. */
#include <OS.h>
#include <errno.h>
#include <netinet/in.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <signal.h>
#include <sys/socket.h>
#include <unistd.h>
static int sFd; static volatile int sDone, sErr;
static void onusr1(int s) { (void)s; }
static void* reader(void* a) { char b[64]; ssize_t r = recv(sFd, b, sizeof(b), 0); sErr = r < 0 ? errno : 0; sDone = 1; return NULL; }
int main(int c, char** v) { { struct sigaction sa; memset(&sa, 0, sizeof(sa)); sa.sa_handler = onusr1; sigaction(SIGUSR1, &sa, NULL); } setvbuf(stdout, NULL, _IOLBF, 0); int rounds = c > 1 ? atoi(v[1]) : 2000, miss = 0, fam[2] = { AF_INET, AF_INET6 };
for (int f = 0; f < 2; f++) { int codes[4] = { 0 };
	for (int i = 0; i < rounds; i++) { sFd = socket(fam[f], SOCK_RAW, 253); if (sFd < 0) { perror("socket"); return 1; }
		sDone = 0; pthread_t t; pthread_create(&t, NULL, reader, NULL); snooze(rand() % 200); close(sFd);
		bigtime_t end = system_time() + 2000000; while (!sDone && system_time() < end) snooze(100);
		if (!sDone) { miss++; printf("%s round %d: recv() still blocked 2 s after close\n", f ? "inet6" : "inet", i); pthread_kill(t, SIGUSR1); }
		pthread_join(t, NULL); codes[sErr == EBADF ? 0 : sErr == B_BAD_SEM_ID ? 1 : sErr == B_INTERRUPTED ? 2 : 3]++; }
	printf("%s: %d rounds, recv() returned EBADF %d, bad sem %d, interrupted %d, other %d\n", f ? "inet6" : "inet", rounds, codes[0], codes[1], codes[2], codes[3]); }
printf("rawclose: %d missed\n", miss); return miss != 0; }
