/* crashcheck.c <dir> <synced size of f0> <f1> ...: after a crash, every synced byte has to be right */
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/stat.h>
#include <unistd.h>

int
main(int argc, char** argv)
{
	static unsigned char b[65536];
	long long bad = 0, total = 0;
	int f;
	for (f = 0; f < argc - 2; f++) {
		char path[1024];
		struct stat st;
		long long want = atoll(argv[f + 2]), o = 0, first = -1, fileBad = 0;
		ssize_t r, i;
		int fd;
		if (want <= 0)
			continue;
		snprintf(path, sizeof(path), "%s/f%d", argv[1], f);
		fd = open(path, O_RDONLY);
		if (fd < 0 || fstat(fd, &st) != 0) {
			printf("f%d missing, %lld bytes synced\n", f, want);
			bad += want;
			continue;
		}
		while (o < want && (r = read(fd, b, sizeof(b))) > 0) {
			for (i = 0; i < r && o < want; i++, o++) {
				if (b[i] != (unsigned char)((o / 512) * 31 + o % 512
						+ f * 77)) {
					if (first < 0)
						first = o;
					fileBad++;
				}
			}
		}
		if (o < want)
			fileBad += want - o;
		if (fileBad != 0) {
			printf("f%d size %lld synced %lld: %lld bad, first %lld\n", f,
				(long long)st.st_size, want, fileBad, first);
		}
		total += want;
		bad += fileBad;
		close(fd);
	}
	printf("crashcheck: %lld synced bytes, %lld bad\n", total, bad);
	return bad != 0;
}
