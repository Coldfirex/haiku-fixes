/* lockcases.c: for each case, lock 0-99, unlock a range, then a child probes
 * 10-bytes windows with F_SETLK and prints which are refused (X) or free (.).
 */
#include <fcntl.h>
#include <stdio.h>
#include <sys/wait.h>
#include <unistd.h>

static int setlk(int fd, int type, off_t start, off_t len)
{
	struct flock fl = { 0 };
	fl.l_type = type; fl.l_whence = SEEK_SET; fl.l_start = start; fl.l_len = len;
	return fcntl(fd, F_SETLK, &fl);
}

int main(void)
{
	static const struct { off_t s, l; const char* want; } c[] = {
		{ 0, 100, ".........." }, { 50, 50, "XXXXX....." }, { 0, 50, ".....XXXXX" },
		{ 40, 20, "XXXX..XXXX" }, { 0, 0, ".........." },
	};
	setvbuf(stdout, NULL, _IONBF, 0);
	for (unsigned i = 0; i < sizeof(c) / sizeof(c[0]); i++) {
		int fd = open("lc.dat", O_RDWR | O_CREAT, 0644);
		int a = setlk(fd, F_WRLCK, 0, 100), b = setlk(fd, F_UNLCK, c[i].s, c[i].l);
		char got[11] = { 0 };
		pid_t p = fork();
		if (p == 0) {
			int f2 = open("lc.dat", O_RDWR);
			for (int w = 0; w < 10; w++) {
				got[w] = setlk(f2, F_WRLCK, w * 10, 10) == 0 ? '.' : 'X';
				setlk(f2, F_UNLCK, w * 10, 10);
			}
			printf("unlock %3lld len %3lld (set %d %d): %s want %s %s\n",
				(long long)c[i].s, (long long)c[i].l, a, b, got, c[i].want,
				__builtin_strcmp(got, c[i].want) ? "WRONG" : "ok");
			_exit(0);
		}
		waitpid(p, NULL, 0);
		close(fd);
		unlink("lc.dat");
	}
	return 0;
}
