/* badranges.c <dir> <files>: list every bad range with what is there instead */
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

static unsigned char
expected(int file, long long offset)
{
	return (unsigned char)((offset / 512) * 31 + offset % 512 + file * 77);
}

int
main(int argc, char** argv)
{
	int f;
	for (f = 0; f < atoi(argv[2]); f++) {
		char path[1024];
		struct stat st;
		unsigned char* b;
		long long i, n = 0;
		int fd;
		snprintf(path, sizeof(path), "%s/f%d", argv[1], f);
		fd = open(path, O_RDONLY);
		if (fd < 0 || fstat(fd, &st) != 0)
			continue;
		b = malloc(st.st_size);
		while (n < st.st_size) {
			ssize_t r = read(fd, b + n, st.st_size - n);
			if (r <= 0)
				break;
			n += r;
		}
		printf("f%d inode %lld size %lld read %lld\n", f,
			(long long)st.st_ino, (long long)st.st_size, n);
		for (i = 0; i < n; i++) {
			long long s = i, z = 0, k;
			if (b[i] == expected(f, i))
				continue;
			/* a range ends at 16 good bytes in a row */
			{
				long long good = 0, e = i;
				for (k = i; k < n && good < 16; k++) {
					if (b[k] == expected(f, k))
						good++;
					else {
						good = 0;
						e = k;
						if (b[k] == 0)
							z++;
					}
				}
				printf("  bad %lld..%lld (%lld bytes, %lld zero), block %lld "
					"+%lld, page +%lld, first bytes %02x %02x %02x %02x want "
					"%02x %02x %02x %02x\n", s, e, e - s + 1, z, s / 2048,
					s % 2048, s % 4096, b[s], b[s + 1], b[s + 2], b[s + 3],
					expected(f, s), expected(f, s + 1), expected(f, s + 2),
					expected(f, s + 3));
				i = e;
			}
		}
		free(b);
		close(fd);
	}
	return 0;
}
