/* e2op rmdir|unlink|remove <path>, e2op rename <from> <to>: one call, prints "done" or "refused: <error>" */
#include <errno.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>
int main(int argc, char** argv)
{
	int r = -1;
	if (argc < 3) return 2;
	errno = 0;
	if (strcmp(argv[1], "rmdir") == 0) r = rmdir(argv[2]);
	else if (strcmp(argv[1], "unlink") == 0) r = unlink(argv[2]);
	else if (strcmp(argv[1], "remove") == 0) r = remove(argv[2]);
	else if (argc > 3) r = rename(argv[2], argv[3]);
	if (r == 0) printf("done\n"); else printf("refused: %s\n", strerror(errno));
	return 0;
}
