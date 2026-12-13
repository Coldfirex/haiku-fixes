/* fdscan: cost of open()/close() and socket()/close() as the number of
 * already-open descriptors grows (lowest-free-slot search). */
#include <OS.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/resource.h>
#include <sys/socket.h>
#include <unistd.h>

static double rate(int sock)
{
	bigtime_t end = system_time() + 1000000, t0 = system_time();
	long n = 0;
	while (system_time() < end) {
		for (int i = 0; i < 64; i++) {
			int fd = sock ? socket(AF_INET, SOCK_DGRAM, 0) : open("/boot/home", O_RDONLY);
			if (fd < 0) { perror("open"); exit(1); }
			close(fd);
		}
		n += 64;
	}
	return n / ((system_time() - t0) / 1e6);
}

int main(int argc, char** argv)
{
	struct rlimit rl;
	getrlimit(RLIMIT_NOFILE, &rl);
	rl.rlim_cur = rl.rlim_max;	// the soft limit may go up to the hard one
	if (setrlimit(RLIMIT_NOFILE, &rl) != 0) perror("setrlimit");
	getrlimit(RLIMIT_NOFILE, &rl);
	printf("# RLIMIT_NOFILE %ld\n# held   open/close/s  socket/close/s\n", (long)rl.rlim_cur);
	int levels[] = { 0, 100, 1000, 4000, 8000 };
	int held = 0;
	for (int l = 0; l < 5; l++) {
		while (held < levels[l]) {
			if (open("/boot/home", O_RDONLY) < 0) { perror("hold"); goto out; }
			held++;
		}
		printf("%6d %12.0f %14.0f\n", held, rate(0), rate(1));
		fflush(stdout);
	}
out:
	return 0;
}
