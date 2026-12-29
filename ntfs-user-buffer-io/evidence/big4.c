/* big4.c: files around and above 4 GiB, contents checked after mounting again.
   big4 write <dir> | big4 check <dir>; exit 0 = all right */
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <unistd.h>

#define G4 (4LL * 1024 * 1024 * 1024)
#define DATA (1024 * 1024)
static char buf[DATA], want[DATA];
static off_t sizes[] = { G4 - 4096, G4, G4 + 100, G4 + 70000, G4 + 3 * DATA };

static void fill(char* b, int seed)
{
	int i;
	for (i = 0; i < DATA; i++)
		b[i] = (char)((i / 7 + i / 4096 * 13 + seed * 31) % 255 + 1);
}

int main(int argc, char** argv)
{
	int i, order, bad = 0, write_ = strcmp(argv[1], "write") == 0;
	for (i = 0; i < 5; i++) {
		for (order = 0; order < 2; order++) {
			char name[512];
			int fd, k, n, wrong = 0;
			struct stat st;
			sprintf(name, "%s/f%d-%s", argv[2], i, order ? "growfirst" : "writefirst");
			fill(want, i * 2 + order);
			fd = open(name, write_ ? O_RDWR | O_CREAT | O_TRUNC : O_RDONLY, 0644);
			if (fd < 0) { printf("BAD open %s: %s\n", name, strerror(errno)); bad++; continue; }
			if (write_) {
				if (order && ftruncate(fd, sizes[i]) != 0) { printf("BAD truncate %s: %s\n", name, strerror(errno)); bad++; }
				n = pwrite(fd, want, DATA, 0);
				if (n != DATA) { printf("BAD write %s: %d %s\n", name, n, strerror(errno)); bad++; }
				if (fsync(fd) != 0) { printf("BAD fsync %s: %s\n", name, strerror(errno)); bad++; }
				if (!order && ftruncate(fd, sizes[i]) != 0) { printf("BAD truncate %s: %s\n", name, strerror(errno)); bad++; }
			} else {
				fstat(fd, &st);
				memset(buf, 0x55, DATA);
				n = pread(fd, buf, DATA, 0);
				for (k = 0; k < DATA; k++)
					if (buf[k] != want[k]) wrong++;
				printf("%s %s size %lld read %d wrong bytes %d\n", n == DATA && wrong == 0 && st.st_size == sizes[i] ? "OK " : "BAD", strrchr(name, '/') + 1, (long long)st.st_size, n, wrong);
				if (n != DATA || wrong != 0 || st.st_size != sizes[i]) bad++;
			}
			close(fd);
		}
	}
	printf("BIG4 %s bad %d\n", argv[1], bad);
	return bad != 0;
}
