// wth <mount> <dir inode> <name> <trigger dir>: open the entry <name> in the directory with the given inode
// (an attribute directory) as a file, wait for <trigger dir>/go-write, write 3000 bytes of 0xAA at 0, wait
// for <trigger dir>/go-close, close. Test tool for #2073.
#include <Entry.h>
#include <File.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

static void
wait_for(const char* dir, const char* name)
{
	char path[1024];
	snprintf(path, sizeof(path), "%s/%s", dir, name);
	struct stat st;
	while (stat(path, &st) != 0)
		usleep(200000);
}

int
main(int argc, char** argv)
{
	if (argc != 5)
		return 2;
	struct stat st;
	if (stat(argv[1], &st) != 0) {
		printf("STAT FAILED\n");
		return 1;
	}
	setvbuf(stdout, NULL, _IONBF, 0);
	entry_ref ref(st.st_dev, atoll(argv[2]), argv[3]);
	BFile file(&ref, B_READ_WRITE);
	if (file.InitCheck() != B_OK) {
		printf("OPEN FAILED: %s\n", strerror(file.InitCheck()));
		return 1;
	}
	off_t size = 0;
	file.GetSize(&size);
	printf("OPENED, size %lld\n", (long long)size);
	wait_for(argv[4], "go-write");
	char buffer[3000];
	memset(buffer, 0xaa, sizeof(buffer));
	ssize_t written = file.WriteAt(0, buffer, sizeof(buffer));
	status_t sync = file.Sync();
	printf("WROTE %ld, sync %s\n", (long)written, strerror(sync));
	wait_for(argv[4], "go-close");
	file.Unset();
	printf("CLOSED\n");
	return 0;
}
