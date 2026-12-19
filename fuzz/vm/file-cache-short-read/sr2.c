/* sr2 <file> <seconds> <chunk KiB> <readers>: like shortread, but every read has its own marker, and a wrong read prints all runs and the last cuts */
#include <OS.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>
enum { SIZE = 4 << 20 };
struct cut { volatile long long to, t0, t1, t2; };
struct sh { volatile int n; struct cut c[64]; };
int main(int c, char** v)
{
	time_t end = time(NULL) + atoi(v[2]); size_t CHUNK = atoi(v[3]) << 10; int nr = atoi(v[4]), i, st, bad = 0; pid_t p[16], w;
	int fd = open(v[1], O_RDWR | O_CREAT | O_TRUNC, 0644);
	struct sh* s = mmap(NULL, sizeof(*s), PROT_READ | PROT_WRITE, MAP_SHARED | MAP_ANONYMOUS, -1, 0);
	char* b = malloc(SIZE);
	memset(b, 0x55, SIZE);
	if (fd < 0 || s == MAP_FAILED || pwrite(fd, b, SIZE, 0) != SIZE) { perror("setup"); return 2; }
	fsync(fd);
	if ((w = fork()) == 0) {
		unsigned r = 1; int n = 0;
		while (time(NULL) < end) {
			off_t to = (rand_r(&r) % (SIZE / 512)) * 512 + rand_r(&r) % 512; struct cut* k = &s->c[(n + 1) % 64];
			k->to = to; k->t1 = k->t2 = 0; k->t0 = system_time(); s->n = ++n;
			ftruncate(fd, to); k->t1 = system_time(); usleep(rand_r(&r) % 3000);
			pwrite(fd, b + to, SIZE - to, to); k->t2 = system_time(); fsync(fd);
		}
		printf("cuts: %d\n", n); fflush(stdout); _exit(0);
	}
	for (i = 0; i < nr; i++) if ((p[i] = fork()) == 0) {
		unsigned r = i + 10; long n = 0, wrong = 0, own = 0; unsigned char* u = malloc(CHUNK); ssize_t g, k;
		while (time(NULL) < end) {
			off_t o = rand_r(&r) % (SIZE - CHUNK); int m = 0x80 + i * 0x18 + n % 23, first, j; bigtime_t a, z; long cnt[256]; ssize_t f = -1, l = -1;
			memset(u, m, CHUNK); first = s->n; a = system_time(); g = pread(fd, u, CHUNK, o); z = system_time(); n++;
			if (g <= 0) continue;
			memset(cnt, 0, sizeof(cnt));
			for (k = 0; k < g; k++) { cnt[u[k]]++; if (u[k] != 0x55 && u[k] != 0) { if (f < 0) f = k; l = k; } }
			if (f < 0) continue;
			if (cnt[m] > 0) own++;
			if (wrong++ < 4) {
				char t[4096]; int q = 0; /* ADD() never writes past t, even when a line is cut */
#define ADD(...) do { if (q < (int)sizeof(t) - 1) { int r_ = snprintf(t + q, sizeof(t) - q, __VA_ARGS__); q += r_ < 0 ? 0 : r_; if (q > (int)sizeof(t) - 1) q = sizeof(t) - 1; } } while (0)
				ADD( "reader %d at %lld got %ld (end %lld), marker %#x; foreign bytes from %lld to %lld:", i, (long long)o, (long)g, (long long)o + g, m, (long long)o + f, (long long)o + l);
				for (j = 0; j < 256; j++) if (cnt[j]) ADD(" %#x*%ld", j, cnt[j]);
				ADD("\n");
				for (j = first > 0 ? first : 1; j <= s->n && j < first + 4; j++) ADD("    cut to %lld at %lld..%lld, filled %lld; read %lld..%lld\n",
					s->c[j % 64].to, s->c[j % 64].t0 - a, s->c[j % 64].t1 - a, s->c[j % 64].t2 ? s->c[j % 64].t2 - a : -1, 0LL, (long long)(z - a));
				write(1, t, q);
			}
		}
		printf("reader %d: %ld reads, %ld wrong, %ld of them with bytes never stored\n", i, n, wrong, own); fflush(stdout); _exit(wrong != 0);
	}
	for (i = 0; i < nr; i++) { waitpid(p[i], &st, 0); if (st != 0) bad = 1; }
	waitpid(w, &st, 0); printf(bad ? "RESULT: BAD\n" : "RESULT: ok\n"); return bad;
}
