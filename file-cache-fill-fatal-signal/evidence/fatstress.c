/* fatstress DIR SECONDS WORKERS TAG   writes files, reads them back
   fatstress -v DIR                    checks every file that is there
   A file's name holds its id and size, its contents depend on both, so the
   check needs nothing else. A write that fails (no memory, no space) is
   counted as refused and the file is removed. C89, for gcc2. */
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#define CHUNK 1048576
#define LIVE 300

static char* buf;
static char* back;
static int bad = 0;

/* each 8 bytes hold the file's id and their place in the file */
static void pat(char* b, unsigned id, long pos, long n)
{
	long i;
	for (i = 0; i < n; i++) {
		unsigned p = (unsigned)((pos + i) / 8);
		int k = (int)((pos + i) % 8);
		unsigned w = k < 4 ? (id ^ 0xa5a5a5a5u) : p + 1;
		b[i] = (char)(w >> (8 * (k % 4)));
	}
}

static void say(const char* what, const char* name, long a, long b)
{
	if (++bad <= 15) {
		printf("BAD %s %s: %ld, want %ld (%s)\n", what, name, a, b,
			strerror(errno));
		fflush(stdout);
	}
}

static void check(const char* path, unsigned id, long size)
{
	struct stat st;
	long at = 0, n, got, i;
	int fd, tries = 0;

	errno = 0;
	while ((fd = open(path, O_RDONLY)) < 0) {
		if (errno == ENOMEM && ++tries < 100) {
			usleep(100000);
			continue;
		}
		say("open", path, fd, 0);
		return;
	}
	if (fstat(fd, &st) != 0 || (long)st.st_size != size) {
		say("size", path, (long)st.st_size, size);
		close(fd);
		return;
	}
	while (at < size) {
		n = size - at > CHUNK ? CHUNK : size - at;
		memset(back, 0xee, n);
		errno = 0;
		got = read(fd, back, n);
		if (got < 0 && errno == ENOMEM && ++tries < 100) {
			usleep(100000);
			continue;
		}
		if (got <= 0) {
			say("read", path, got, n);
			break;
		}
		pat(buf, id, at, got);
		if (memcmp(buf, back, got) != 0) {
			for (i = 0; i < got && buf[i] == back[i]; i++)
				;
			printf("at %ld of %ld: got %02x, want %02x\n", at + i, size,
				(unsigned char)back[i], (unsigned char)buf[i]);
			say("contents", path, at + i, size);
			break;
		}
		at += got;
	}
	close(fd);
}

static void walk(const char* dir, long* files)
{
	DIR* d = opendir(dir);
	struct dirent* e;
	struct stat st;
	char p[1024];
	unsigned id;
	long size;
	char* s;

	if (d == NULL) {
		say("opendir", dir, 0, 0);
		return;
	}
	while ((e = readdir(d)) != NULL) {
		if (e->d_name[0] == '.')
			continue;
		sprintf(p, "%s/%s", dir, e->d_name);
		if (stat(p, &st) != 0) {
			say("stat", p, -1, 0);
			continue;
		}
		if (S_ISDIR(st.st_mode)) {
			walk(p, files);
			continue;
		}
		s = strstr(e->d_name, "-id");
		if (s == NULL || sscanf(s, "-id%u-size%ld-", &id, &size) != 2) {
			say("name", p, 0, 0);
			continue;
		}
		check(p, id, size);
		(*files)++;
	}
	closedir(d);
}

static int worker(const char* dir, int seconds, int w, const char* tag)
{
	static char live[LIVE][400];
	static unsigned ids[LIVE];
	static long sizes[LIVE];
	char sub[300], p[400];
	time_t end = time(NULL) + seconds;
	long made = 0, refused = 0, big = 0, dirs = 0, kept = 0;
	unsigned id = (unsigned)w * 10000000u + 1;
	int i, fd, n = 0, r;

	sub[0] = 0;
	srand(w * 7919 + seconds);
	while (time(NULL) < end) {
		long size, at = 0, len, got;
		int slot = rand() % LIVE, failed = 0;

		if (n-- <= 0) {
			sprintf(sub, "%s/%s-w%d-d%ld", dir, tag, w, dirs++);
			if (mkdir(sub, 0755) != 0) {
				refused++;
				n = 0;
				usleep(50000);
				continue;
			}
			n = 400;
		}
		if (live[slot][0]) {
			check(live[slot], ids[slot], sizes[slot]);
			if (unlink(live[slot]) != 0)
				say("unlink", live[slot], -1, 0);
			live[slot][0] = 0;
		}
		r = rand() % 100;
		size = r < 50 ? 1 + rand() % 64 : r < 90 ? 1 + rand() % 65536
			: 1 + (rand() % 1024) * 2048L;
		id++;
		sprintf(p, "%s/a-long-file-name-that-needs-some-entries-id%u-size%ld-.dat",
			sub, id, size);
		errno = 0;
		fd = open(p, O_WRONLY | O_CREAT | O_EXCL, 0644);
		if (fd < 0) {
			if (errno != ENOMEM && errno != ENOSPC)
				say("create", p, fd, 0);
			refused++;
			usleep(20000);
			if (access(p, F_OK) == 0)
				unlink(p);
			continue;
		}
		while (at < size) {
			len = size > 65536 ? CHUNK : 1 + rand() % 20000;
			if (len > size - at)
				len = size - at;
			pat(buf, id, at, len);
			errno = 0;
			got = write(fd, buf, len);
			if (got <= 0) {
				if (errno != ENOMEM && errno != ENOSPC)
					say("write", p, got, len);
				failed = 1;
				break;
			}
			at += got;
		}
		if (close(fd) != 0) {
			say("close", p, -1, 0);
			failed = 1;
		}
		if (failed) {
			refused++;
			if (unlink(p) != 0)
				say("unlink refused", p, -1, 0);
			continue;
		}
		made++;
		if (size > 65536)
			big++;
		check(p, id, size);
		strcpy(live[slot], p);
		ids[slot] = id;
		sizes[slot] = size;
	}
	for (i = 0; i < LIVE; i++) {
		if (live[i][0])
			kept++;
	}
	printf("worker %d: files %ld (over 64 KB %ld), directories %ld, refused %ld, "
		"kept %ld, bad %d\n", w, made, big, dirs, refused, kept, bad);
	fflush(stdout);
	return bad != 0 || made == 0;
}

int main(int argc, char** argv)
{
	int i, st, failed = 0, n;
	long files = 0;

	buf = (char*)malloc(CHUNK);
	back = (char*)malloc(CHUNK);
	if (buf == NULL || back == NULL)
		return 2;
	memset(buf, 1, CHUNK);
	memset(back, 1, CHUNK);
	if (argc == 3 && strcmp(argv[1], "-v") == 0) {
		walk(argv[2], &files);
		printf("VERIFY files %ld bad %d\n", files, bad);
		return bad != 0;
	}
	if (argc != 5)
		return 2;
	n = atoi(argv[3]);
	fflush(stdout);
	for (i = 0; i < n; i++) {
		if (fork() == 0)
			_exit(worker(argv[1], atoi(argv[2]), i, argv[4]));
	}
	while (wait(&st) > 0) {
		if (st != 0) {
			failed++;
			if (WIFSIGNALED(st))
				printf("a worker was killed by signal %d\n", WTERMSIG(st));
		}
	}
	printf("FATSTRESS workers %d failed %d\n", n, failed);
	return failed != 0;
}
