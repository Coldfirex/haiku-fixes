#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>
/* six processes write lines through one open file: POSIX (2.9.7) wants all lines in it */
int main(int c, char** v) {
	int fd = open(v[1], O_CREAT | O_TRUNC | O_WRONLY | (c > 2 ? O_APPEND : 0), 0644), i, n;
	char b[32]; struct stat st;
	memset(b, 'x', 32); b[31] = '\n';
	for (i = 0; i < 6; i++)
		if (fork() == 0) { for (n = 0; n < 20000; n++) write(fd, b, 32); _exit(0); }
	while (wait(NULL) > 0);
	fstat(fd, &st);
	printf("%s: %ld of %d lines\n", c > 2 ? "append" : "shared position", (long)st.st_size / 32, 6 * 20000);
	return 0;
}
