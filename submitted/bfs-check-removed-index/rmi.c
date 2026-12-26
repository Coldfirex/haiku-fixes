/*
 * rmi: helper for rmi.sh (removed index, still held by a query, and checkfs).
 *
 * rmi make <dir>		creates the test files, with attributes
 * rmi hold <dir> <query> <file>
 *				opens a live query, reads all its entries, writes their
 *				number to <file>, and waits until it is killed
 * rmi sum <dir>		prints all files: inode, size, checksums of the data and
 *				of each attribute
 * rmi names <dir>		prints the name each inode has of its own, as a query
 *				returns it (needs the "name" index)
 * rmi part <dir> <count>	starts a repairing check (the same ioctls and flags as
 *				checkfs), visits <count> nodes, and stops, like a checkfs
 *				that is interrupted
 *
 * <dir> must be the root of a scratch BFS volume.
 * C89 declarations, for gcc 2.95 as well.
 */
#include <OS.h>
#include <StorageDefs.h>
#include <SupportDefs.h>
#include <TypeConstants.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <fs_attr.h>
#include <fs_info.h>
#include <fs_query.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/stat.h>
#include <unistd.h>

/* from src/add-ons/kernel/file_systems/bfs/bfs_control.h */
#define BFS_IOCTL_START_CHECKING	14201
#define BFS_IOCTL_CHECK_NEXT_NODE	14203
#define BFS_IOCTL_CHECK_MAGIC		'BChk'
#define ALL_FIX_FLAGS			(1 | 2 | 4 | 8 | 16)

struct check_control {
	uint32		magic;
	uint32		pass;
	uint32		flags;
	char		name[B_FILE_NAME_LENGTH];
	ino_t		inode;
	uint32		mode;
	uint32		errors;
	struct {
		uint64	missing;
		uint64	already_set;
		uint64	freed;

		uint64	direct_block_runs;
		uint64	indirect_block_runs;
		uint64	indirect_array_blocks;
		uint64	double_indirect_block_runs;
		uint64	double_indirect_array_blocks;
		uint64	blocks_in_direct;
		uint64	blocks_in_indirect;
		uint64	blocks_in_double_indirect;
		uint64	partial_block_runs;
		uint32	block_size;
	} stats;
	status_t	status;
};

#define FILES	10

static char sBuffer[65536];


static void
die(const char* what)
{
	printf("RMI FAILED: %s: %s\n", what, strerror(errno));
	exit(2);
}


static void
print_name(const char* name)
{
	for (; *name != '\0'; name++) {
		unsigned char c = (unsigned char)*name;
		if (c <= ' ' || c >= 127 || c == '\\')
			printf("\\x%02x", c);
		else
			putchar(c);
	}
}


static void
attr(int fd, const char* name, uint32 type, const void* data, size_t size)
{
	if (fs_write_attr(fd, name, type, 0, data, size) != (ssize_t)size)
		die(name);
}


static void
add_attrs(int fd, int i)
{
	char text[32];
	int32 i32 = i;
	int64 i64 = i;
	float flt = i + 0.5;
	double dbl = i + 0.5;

	/* the files 6 and up have the same string: duplicates in the index */
	sprintf(text, "key%d", i < 6 ? i : 6);
	attr(fd, "rmi_str", B_STRING_TYPE, text, strlen(text) + 1);
	attr(fd, "rmi_i32", B_INT32_TYPE, &i32, sizeof(i32));
	attr(fd, "rmi_i64", B_INT64_TYPE, &i64, sizeof(i64));
	attr(fd, "rmi_flt", B_FLOAT_TYPE, &flt, sizeof(flt));
	attr(fd, "rmi_dbl", B_DOUBLE_TYPE, &dbl, sizeof(dbl));
	attr(fd, "rmi_oth", B_STRING_TYPE, "other", 6);
}


static void
make_file(const char* path, size_t size, int i)
{
	size_t done, part;
	int fd = open(path, O_RDWR | O_CREAT | O_EXCL, 0644);
	if (fd < 0)
		die(path);
	for (done = 0; done < size; done += part) {
		part = size - done;
		if (part > sizeof(sBuffer))
			part = sizeof(sBuffer);
		memset(sBuffer, 'a' + (int)((done / sizeof(sBuffer) + i) % 26), part);
		if (write(fd, sBuffer, part) != (ssize_t)part)
			die("write");
	}
	if (i > 0)
		add_attrs(fd, i);
	if (close(fd) != 0)
		die("close");
}


static int
make(const char* dir)
{
	char path[1024];
	int i, fd;

	/* file 1 is large, its blocks are easy to see if they are not freed */
	for (i = 1; i <= FILES; i++) {
		sprintf(path, "%s/f%d", dir, i);
		make_file(path, i == 1 ? 8 * 1024 * 1024 + 1 : i * 4096 + 1, i);
	}

	/* a directory that is in the indices, too */
	sprintf(path, "%s/dir", dir);
	if (mkdir(path, 0755) != 0)
		die("mkdir");
	fd = open(path, O_RDONLY);
	if (fd < 0)
		die("open directory");
	add_attrs(fd, FILES + 1);
	close(fd);
	sprintf(path, "%s/dir/inner", dir);
	make_file(path, 5001, 0);
	return 0;
}


static int
hold(const char* dir, const char* predicate, const char* ready)
{
	port_id port = create_port(200, "rmi live query");
	dev_t device = dev_for_path(dir);
	DIR* query;
	FILE* out;
	int count = 0;

	if (port < 0 || device < 0)
		die("port or device");
	query = fs_open_live_query(device, predicate, B_LIVE_QUERY, port, 1);
	if (query == NULL)
		die("fs_open_live_query");

	/* the kernel only opens the index when the first entry is read */
	while (fs_read_query(query) != NULL)
		count++;

	out = fopen(ready, "w");
	if (out == NULL)
		die(ready);
	fprintf(out, "%d\n", count);
	fclose(out);

	while (1)
		snooze(1000000);
	return 0;
}


static unsigned long
add_sum(unsigned long sum, const char* data, ssize_t size)
{
	ssize_t i;
	for (i = 0; i < size; i++)
		sum = (sum * 31 + (unsigned char)data[i]) & 0xffffffffUL;
	return sum;
}


static void
sum_attrs(int fd)
{
	struct dirent* entry;
	DIR* dir = fs_fopen_attr_dir(fd);
	if (dir == NULL)
		die("fs_fopen_attr_dir");
	while ((entry = fs_read_attr_dir(dir)) != NULL) {
		struct attr_info info;
		ssize_t size;
		if (fs_stat_attr(fd, entry->d_name, &info) != 0) {
			printf(" %s=UNREADABLE", entry->d_name);
			continue;
		}
		size = fs_read_attr(fd, entry->d_name, info.type, 0, sBuffer,
			sizeof(sBuffer));
		printf(" %s=%lx/%ld/%lx", entry->d_name, (unsigned long)info.type,
			(long)info.size, add_sum(7, sBuffer, size));
	}
	fs_close_attr_dir(dir);
}


static int
sum(const char* path)
{
	struct dirent* entry;
	DIR* dir = opendir(path);
	int bad = 0;

	if (dir == NULL) {
		printf("%s UNREADABLE %s\n", path, strerror(errno));
		return 1;
	}
	while ((entry = readdir(dir)) != NULL) {
		char name[1024];
		struct stat st;
		unsigned long value = 7;
		ssize_t bytes = 0;
		int fd;

		if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0)
			continue;
		sprintf(name, "%s/%s", path, entry->d_name);
		fd = open(name, O_RDONLY);
		if (fd < 0 || fstat(fd, &st) != 0) {
			printf("%s UNREADABLE %s\n", name, strerror(errno));
			bad = 1;
			if (fd >= 0)
				close(fd);
			continue;
		}
		if (S_ISREG(st.st_mode)) {
			while ((bytes = read(fd, sBuffer, sizeof(sBuffer))) > 0)
				value = add_sum(value, sBuffer, bytes);
		}
		printf("%s inode %lld size %lld data %lx%s", name,
			(long long)st.st_ino,
			S_ISREG(st.st_mode) ? (long long)st.st_size : 0LL, value,
			bytes < 0 ? " READ ERROR" : "");
		sum_attrs(fd);
		printf("\n");
		close(fd);
		if (S_ISDIR(st.st_mode))
			bad |= sum(name);
	}
	closedir(dir);
	return bad;
}


static int
names(const char* dir)
{
	struct dirent* entry;
	int count = 0;
	DIR* query = fs_open_query(dev_for_path(dir), "name=*", 0);
	if (query == NULL)
		die("fs_open_query");
	while ((entry = fs_read_query(query)) != NULL) {
		printf("inode %lld name ", (long long)entry->d_ino);
		print_name(entry->d_name);
		printf("\n");
		count++;
	}
	fs_close_query(query);
	return count > 0 ? 0 : 1;
}


static int
part(const char* dir, int count)
{
	struct check_control control;
	int i, fd = open(dir, O_RDONLY);
	if (fd < 0)
		die("open volume");

	memset(&control, 0, sizeof(control));
	control.magic = BFS_IOCTL_CHECK_MAGIC;
	control.flags = ALL_FIX_FLAGS;
	if (ioctl(fd, BFS_IOCTL_START_CHECKING, &control, sizeof(control)) < 0)
		die("start checking");
	for (i = 0; i < count; i++) {
		if (ioctl(fd, BFS_IOCTL_CHECK_NEXT_NODE, &control, sizeof(control))
				!= 0)
			break;
	}
	/* the kernel stops the check */
	close(fd);
	printf("PART %d nodes visited, then stopped\n", i);
	return i == count ? 0 : 3;
}


int
main(int argc, char** argv)
{
	if (argc == 3 && strcmp(argv[1], "make") == 0)
		return make(argv[2]);
	if (argc == 5 && strcmp(argv[1], "hold") == 0)
		return hold(argv[2], argv[3], argv[4]);
	if (argc == 3 && strcmp(argv[1], "sum") == 0)
		return sum(argv[2]);
	if (argc == 3 && strcmp(argv[1], "names") == 0)
		return names(argv[2]);
	if (argc == 4 && strcmp(argv[1], "part") == 0)
		return part(argv[2], atoi(argv[3]));
	fprintf(stderr, "usage: see the top of rmi.c\n");
	return 1;
}
