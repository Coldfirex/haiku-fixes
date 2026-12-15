/*
 * mapmany: time to unmap many shared mappings of one file page, each of them
 * written to (the case stress-ng msyncmany/mmapmany hangs on).
 * Usage: mapmany [mappings (8192)]
 */
#include <OS.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/mman.h>
#include <unistd.h>


int
main(int argc, char** argv)
{
	int count = argc > 1 ? atoi(argv[1]) : 8192;
	char path[] = "/boot/home/mapmanyXXXXXX";
	int fd = mkstemp(path);
	if (fd < 0 || ftruncate(fd, B_PAGE_SIZE) != 0) {
		perror("file");
		return 1;
	}
	unlink(path);

	char** maps = (char**)malloc(count * sizeof(char*));
	if (maps == NULL)
		return 1;
	for (int i = 0; i < count; i++) {
		maps[i] = (char*)mmap(NULL, B_PAGE_SIZE, PROT_READ | PROT_WRITE,
			MAP_SHARED, fd, 0);
		if (maps[i] == MAP_FAILED) {
			perror("mmap");
			return 1;
		}
		maps[i][i % B_PAGE_SIZE] = 1;
	}

	bigtime_t start = system_time();
	for (int i = 0; i < count; i++)
		munmap(maps[i], B_PAGE_SIZE);
	printf("mapmany %d mappings: unmapped in %lld us\n", count,
		(long long)(system_time() - start));
	return 0;
}
