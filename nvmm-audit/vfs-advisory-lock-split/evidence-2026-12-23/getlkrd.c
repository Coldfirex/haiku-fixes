/* getlkrd.c: the parent holds a read lock on 0-99. A child asks F_GETLK for a
 * read lock on 10-19 (POSIX: F_UNLCK, it could be placed), then really takes
 * it with F_SETLK, and asks F_GETLK for a write lock (must report F_RDLCK).
 */
#include <fcntl.h>
#include <stdio.h>
#include <sys/wait.h>
#include <unistd.h>

static const char* name(int t)
{
	return t == F_UNLCK ? "F_UNLCK" : t == F_RDLCK ? "F_RDLCK" : "F_WRLCK";
}

int main(void)
{
	setvbuf(stdout, NULL, _IONBF, 0);
	int fd = open("gr.dat", O_RDWR | O_CREAT, 0644);
	struct flock fl = { 0 };
	fl.l_type = F_RDLCK; fl.l_whence = SEEK_SET; fl.l_start = 0; fl.l_len = 100;
	printf("parent read lock 0-99: %d\n", fcntl(fd, F_SETLK, &fl));
	if (fork() == 0) {
		int f2 = open("gr.dat", O_RDWR);
		struct flock q = { 0 };
		q.l_type = F_RDLCK; q.l_whence = SEEK_SET; q.l_start = 10; q.l_len = 10;
		fcntl(f2, F_GETLK, &q);
		printf("F_GETLK read 10-19: %s (want F_UNLCK) %s\n", name(q.l_type),
			q.l_type == F_UNLCK ? "ok" : "WRONG");
		struct flock r = { 0 };
		r.l_type = F_RDLCK; r.l_whence = SEEK_SET; r.l_start = 10; r.l_len = 10;
		printf("F_SETLK read 10-19: %d (want 0)\n", fcntl(f2, F_SETLK, &r));
		struct flock w = { 0 };
		w.l_type = F_WRLCK; w.l_whence = SEEK_SET; w.l_start = 50; w.l_len = 10;
		fcntl(f2, F_GETLK, &w);
		printf("F_GETLK write 50-59: %s (want F_RDLCK) %s\n", name(w.l_type),
			w.l_type == F_RDLCK ? "ok" : "WRONG");
		_exit(0);
	}
	wait(NULL);
	close(fd);
	unlink("gr.dat");
	return 0;
}
