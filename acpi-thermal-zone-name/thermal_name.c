/* Exercise B_GET_DEVICE_NAME and read() on every acpi_thermal zone. */
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>
#include <sys/ioctl.h>
#include <Drivers.h>

static void
query(int fd, size_t size)
{
	char buffer[256];
	memset(buffer, 'X', sizeof(buffer));
	buffer[sizeof(buffer) - 1] = '\0';
	int rc = ioctl(fd, B_GET_DEVICE_NAME, buffer, size);
	if (rc != 0)
		printf("  name(len %3zu): error %s\n", size, strerror(errno));
	else
		printf("  name(len %3zu): \"%.*s\"\n", size, (int)size, buffer);
}

int
main(void)
{
	const char* base = "/dev/power/acpi_thermal";
	DIR* dir = opendir(base);
	if (dir == NULL) {
		perror(base);
		return 1;
	}
	struct dirent* entry;
	while ((entry = readdir(dir)) != NULL) {
		if (entry->d_name[0] == '.')
			continue;
		char path[256];
		snprintf(path, sizeof(path), "%s/%s", base, entry->d_name);
		int fd = open(path, O_RDONLY);
		if (fd < 0) {
			perror(path);
			continue;
		}
		printf("%s\n", path);
		query(fd, 256);
		query(fd, 4);
		char text[512];
		ssize_t n = read(fd, text, sizeof(text) - 1);
		if (n > 0) {
			text[n] = '\0';
			printf("%s", text);
		}
		close(fd);
	}
	closedir(dir);
	return 0;
}
