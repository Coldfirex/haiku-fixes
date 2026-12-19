/*
 * negtrunc: ftruncate()/truncate() with a negative length must fail with
 * EINVAL and leave the file alone (POSIX). Usage: negtrunc <file>
 */
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>


static int sBad = 0;


static void
check_truncate(const char* what, int r, int e, int fd, off_t expectedSize)
{
	struct stat st;

	fstat(fd, &st);
	printf("%s: %d errno %s; size %lld\n", what, r,
		r == 0 ? "-" : strerror(e), (long long)st.st_size);
	if (r == 0 || e != EINVAL || st.st_size != expectedSize)
		sBad++;
}


static void
check_write(int fd, off_t pos, const char* buf, size_t size,
	off_t expectedSize)
{
	struct stat st;
	ssize_t w = pwrite(fd, buf, size, pos);
	int e = errno;

	fstat(fd, &st);
	printf("write at %lld: %zd %s; size %lld\n", (long long)pos, w,
		w < 0 ? strerror(e) : "ok", (long long)st.st_size);
	if (w != (ssize_t)size || st.st_size != expectedSize)
		sBad++;
}


int
main(int argc, char** argv)
{
	char buf[4096];
	int fd, r;

	if (argc != 2)
		return 2;
	fd = open(argv[1], O_RDWR | O_CREAT | O_TRUNC, 0644);
	if (fd < 0) {
		perror("open");
		return 2;
	}
	memset(buf, 'x', sizeof(buf));
	check_write(fd, 0, buf, sizeof(buf), 4096);

	r = ftruncate(fd, (off_t)-1);
	check_truncate("ftruncate(-1)", r, errno, fd, 4096);
	r = truncate(argv[1], (off_t)-1);
	check_truncate("truncate(-1)", r, errno, fd, 4096);
	check_write(fd, 4096, buf, sizeof(buf), 8192);

	/* as stress-ng --hdd does it: truncate to 0 first */
	if (ftruncate(fd, 0) != 0) {
		perror("ftruncate 0");
		return 2;
	}
	r = ftruncate(fd, (off_t)-1);
	check_truncate("empty file ftruncate(-1)", r, errno, fd, 0);
	check_write(fd, 0, buf, sizeof(buf), 4096);

	close(fd);
	unlink(argv[1]);
	printf("%s\n", sBad == 0 ? "NEGTRUNC PASS" : "NEGTRUNC FAIL");
	return sBad != 0;
}
