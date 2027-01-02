/* areap f|a|x PROCS SECONDS: PROCS processes, each alone: f = page faults in 64 MiB areas, a = create area, touch 1 page, delete, x = fork + exit */
#include <OS.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
#include <sys/wait.h>
int main(int c, char** v) {
	int n = atoi(v[2]), sec = atoi(v[3]), i, fd[2]; char m = v[1][0]; long long sum = 0, k; bigtime_t end;
	if (pipe(fd) != 0) return 1;
	end = system_time() + 300000 + sec * 1000000LL;
	for (i = 0; i < n; i++) {
		if (fork() == 0) {
			size_t size = m == 'f' ? 64 << 20 : 65536, o; k = 0; snooze_until(end - sec * 1000000LL, B_SYSTEM_TIMEBASE);
			while (system_time() < end) {
				void* p; area_id a; pid_t ch;
				if (m == 'x') { ch = fork(); if (ch == 0) _exit(0); if (ch < 0) { printf("fork failed\n"); break; } waitpid(ch, NULL, 0); k++; continue; }
				a = create_area("t", &p, B_ANY_ADDRESS, size, B_NO_LOCK, B_READ_AREA | B_WRITE_AREA); if (a < 0) { printf("create_area failed\n"); break; }
				if (m == 'a') { *(volatile char*)p = 1; k++; }
				else for (o = 0; o < size; o += B_PAGE_SIZE) { ((volatile char*)p)[o] = 1; k++; if ((o & 0xfffff) == 0 && system_time() >= end) break; }
				delete_area(a);
			}
			fflush(stdout); write(fd[1], &k, sizeof(k)); _exit(0);
		}
	}
	close(fd[1]); i = 0; while (read(fd[0], &k, sizeof(k)) == sizeof(k)) { sum += k; i++; } while (wait(NULL) > 0) {}
	printf("areap %c %d procs: %lld /s (%d reported)\n", m, n, sum / sec, i); return 0;
}
