/* tgrow DIR FILES SECONDS: grows closed files with truncate(), so that their preallocated blocks are only trimmed when the node is freed */
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>

int main(int argc, char** argv)
{
	if (argc < 4) return 2;
	int n = atoi(argv[2]); time_t end = time(NULL) + atoi(argv[3]); long grown = 0, failed = 0, wrong = 0;
	mkdir(argv[1], 0755);
	for (long k = 0; time(NULL) < end; k++) {
		char p[1024]; struct stat st; snprintf(p, sizeof(p), "%s/t%05ld", argv[1], k % n);
		off_t size = 5000 + (k / n % 40) * 5000;
		if (size == 5000) { int fd = open(p, O_CREAT | O_TRUNC | O_WRONLY, 0644); if (fd < 0) { failed++; continue; } if (write(fd, "x", 1) != 1) failed++; close(fd); }
		if (truncate(p, size) != 0) { failed++; continue; }
		grown++;
		if (stat(p, &st) != 0 || st.st_size != size) wrong++;
	}
	printf("tgrow: grown %ld failed %ld wrong size %ld\n", grown, failed, wrong);
	return wrong != 0;
}
