/* sl <thread name> <target length> <link>: symlink() from a thread with that name */
#include <OS.h>
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
int main(int argc, char** argv)
{
	char target[1024]; int length = atoi(argv[2]); int result; int error;
	memset(target, 'x', sizeof(target)); target[length] = '\0';
	rename_thread(find_thread(NULL), argv[1]);
	result = symlink(target, argv[3]); error = errno;
	rename_thread(find_thread(NULL), "sl");
	printf("symlink thread=%s length=%d: %s\n", argv[1], length, result == 0 ? "OK" : strerror(error));
	return result != 0;
}
