/* attrsig DIR SIZE_MB TIMER SIGNAL DELAY_MS KEEP: a program grows a BFS
   attribute to SIZE_MB by writing one byte at its end, and gets SIGNAL (0 =
   none) after DELAY_MS. KEEP bytes of 'K' are in the attribute before. Another
   program writes files all the time. Afterwards the whole attribute is read:
   the first KEEP bytes must be 'K', the rest zero. TIMER 1: the program catches
   a SIGALRM every 500 us. C89. */
#include <errno.h>
#include <fcntl.h>
#include <fs_attr.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/time.h>
#include <sys/wait.h>
#include <TypeConstants.h>
#include <unistd.h>
static char buf[1 << 20];
static void on_alarm(int sig) { (void)sig; }
static double now(void) { struct timeval tv; gettimeofday(&tv, NULL); return tv.tv_sec + tv.tv_usec / 1e6; }
int main(int argc, char** argv)
{
	char path[1024], dirty[1024];
	off_t size, at; long keep, got, i; int timer, sig, delay, fd, status, bad = 0, early = 0;
	pid_t writer, child; double start, took; struct attr_info info;
	if (argc != 7) return 2;
	setvbuf(stdout, NULL, _IONBF, 0);
	size = (off_t)atoi(argv[2]) << 20; timer = atoi(argv[3]); sig = atoi(argv[4]); delay = atoi(argv[5]); keep = atol(argv[6]);
	sprintf(path, "%s/attrsig-file", argv[1]); sprintf(dirty, "%s/attrsig-dirty", argv[1]);
	unlink(path); fd = open(path, O_RDWR | O_CREAT, 0644);
	if (fd < 0) { printf("BAD open\n"); return 1; }
	memset(buf, 'K', sizeof(buf));
	if (keep > 0 && fs_write_attr(fd, "big", B_RAW_TYPE, 0, buf, keep) != keep) { printf("BAD first part\n"); return 1; }
	writer = fork();
	if (writer == 0) {
		memset(buf, 0x5a, sizeof(buf));
		for (;;) {
			int d = open(dirty, O_WRONLY | O_CREAT | O_TRUNC, 0644);
			if (d < 0) _exit(1);
			for (i = 0; i < 256; i++) if (write(d, buf, sizeof(buf)) < 0) break;
			close(d);
		}
	}
	sleep(2);
	child = fork();
	if (child == 0) {
		struct sigaction action; struct itimerval t;
		memset(&action, 0, sizeof(action)); action.sa_handler = on_alarm; sigemptyset(&action.sa_mask); sigaction(SIGALRM, &action, NULL);
		signal(SIGINT, SIG_DFL); signal(SIGTERM, SIG_DFL);
		t.it_interval.tv_sec = 0; t.it_interval.tv_usec = 500; t.it_value = t.it_interval;
		if (timer) setitimer(ITIMER_REAL, &t, NULL);
		if (fs_write_attr(fd, "big", B_RAW_TYPE, size - 1, "", 1) != 1) _exit(errno == EINTR ? 4 : 5);
		_exit(0);
	}
	start = now();
	if (sig) {
		usleep(delay * 1000);
		if (waitpid(child, &status, WNOHANG) == child) early = 1;
		else { start = now(); kill(child, sig); }
	}
	while (!early && waitpid(child, &status, WNOHANG) != child) usleep(10000);
	took = now() - start;
	kill(writer, SIGKILL); waitpid(writer, NULL, 0); unlink(dirty);
	if (early) printf("NOT REACHED: the fill ended before the signal\n");
	printf("ended after %.2f s, %s %d\n", took, WIFSIGNALED(status) ? "signal" : "exit", WIFSIGNALED(status) ? WTERMSIG(status) : WEXITSTATUS(status));
	if (fs_stat_attr(fd, "big", &info) != 0) { printf("attribute gone\n"); if (keep > 0) bad++; info.size = 0; }
	else printf("attribute size %lld\n", (long long)info.size);
	if (info.size != 0 && info.size != keep && info.size != size) { printf("BAD size\n"); bad++; }
	if (sig == 0 && info.size != size) { printf("BAD size without a signal\n"); bad++; }
	for (at = 0; at < info.size; at += got) {
		got = fs_read_attr(fd, "big", B_RAW_TYPE, at, buf, sizeof(buf));
		if (got <= 0) { printf("BAD read at %lld: %ld\n", (long long)at, got); bad++; break; }
		for (i = 0; i < got; i++) if (buf[i] != (at + i < keep ? 'K' : 0)) { printf("BAD byte 0x%02x at %lld\n", (unsigned char)buf[i], (long long)(at + i)); bad++; break; }
		if (bad > 3) break;
	}
	close(fd); unlink(path);
	printf("%s\n", bad ? "RESULT BAD" : "RESULT ok");
	return bad != 0;
}
