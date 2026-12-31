/* Write to an existing attribute opened without O_CREAT; its type must stay. */
#include <fcntl.h>
#include <fs_attr.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static int
test(int file, const char* what, size_t size, size_t writeSize,
	int rounds)
{
	int i, wrong = 0, failed = 0, shown = 0;
	char* data = (char*)malloc(size);
	memset(data, 'x', size);
	for (i = 0; i < rounds; i++) {
		struct attr_info info;
		char name[32];
		int fd;
		sprintf(name, "test:%s%d", what, i % 8);
		fs_remove_attr(file, name);
		if (fs_write_attr(file, name, 0x54455354, 0, data, size)
				!= (ssize_t)size) {
			failed++;
			continue;
		}
		fd = fs_fopen_attr(file, name, 0x54455354, O_WRONLY);
		if (fd < 0 || write(fd, data, writeSize)
				!= (ssize_t)writeSize)
			failed++;
		if (fd >= 0)
			close(fd);
		if (fs_stat_attr(file, name, &info) != 0) {
			failed++;
			continue;
		}
		if (info.type != 0x54455354) {
			wrong++;
			if (shown++ < 6)
				printf("  type now 0x%08lx\n", (unsigned long)info.type);
		}
	}
	printf("%s (%lu bytes): %d rounds, wrong type %d, failed %d\n", what,
		(unsigned long)size, rounds, wrong, failed);
	free(data);
	return wrong + failed;
}

int
main(void)
{
	int bad, file = open("attrtype.tmp", O_RDWR | O_CREAT | O_TRUNC, 0644);
	if (file < 0) {
		perror("open");
		return 2;
	}
	bad = test(file, "small", 20, 3, 200);
	bad += test(file, "large", 20000, 3, 200);
	/* too big for the inode: the attribute stays in its own file */
	bad += test(file, "kept", 20000, 5000, 200);
	close(file);
	unlink("attrtype.tmp");
	printf("%s\n", bad ? "FAIL" : "PASS");
	return bad != 0;
}
