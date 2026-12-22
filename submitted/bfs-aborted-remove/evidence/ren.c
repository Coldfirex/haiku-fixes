#include <errno.h>
#include <stdio.h>
#include <string.h>

/* ren: one rename() call, for tests (mv can copy when rename() fails). */
int
main(int argc, char** argv)
{
	if (argc != 3)
		return 2;
	if (rename(argv[1], argv[2]) != 0) {
		printf("%s\n", strerror(errno));
		return 1;
	}
	return 0;
}
