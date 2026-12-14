/* portpong: N process pairs bounce a 64-byte message over two kernel ports
 * (the IPC app_server clients use) for <s> seconds; prints total round trips/s.
 * Usage: portpong <pairs> <secs> */
#include <OS.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
#include <sys/mman.h>
#include <sys/wait.h>
int main(int argc, char **argv)
{
	int pairs = argc > 1 ? atoi(argv[1]) : 1;
	double secs = argc > 2 ? atof(argv[2]) : 3;
	long *res = mmap(NULL, 4096, PROT_READ | PROT_WRITE, MAP_SHARED | MAP_ANON, -1, 0);
	for (int p = 0; p < pairs; p++) {
		port_id a = create_port(1, "pp a"), b = create_port(1, "pp b");
		if (fork() == 0) {
			char buf[64]; int32 code;
			while (read_port(a, &code, buf, sizeof(buf)) >= 0 && code == 1)
				write_port(b, 1, buf, sizeof(buf));
			_exit(0);
		}
		if (fork() == 0) {
			char buf[64] = {0}; int32 code; long n = 0;
			bigtime_t end = system_time() + (bigtime_t)(secs * 1e6);
			while (system_time() < end) {
				write_port(a, 1, buf, sizeof(buf));
				read_port(b, &code, buf, sizeof(buf));
				n++;
			}
			write_port(a, 0, buf, sizeof(buf));
			res[p] = n;
			_exit(0);
		}
	}
	while (wait(NULL) > 0)
		;
	long total = 0;
	for (int p = 0; p < pairs; p++)
		total += res[p];
	printf("portpong pairs %d: %.0f round trips/s total, %.0f per pair\n",
		pairs, total / secs, total / secs / pairs);
	return 0;
}
