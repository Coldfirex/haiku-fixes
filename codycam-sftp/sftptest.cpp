/*
 * sftptest: CodyCam's SftpClient outside CodyCam.
 *   sftptest host <server>   Connect() with a fake "sftp" first in PATH,
 *                            which prints its arguments; shows the command
 *   sftptest delete          deletes a client that never connected
 * Each runs in a child; the parent reports how the child ended.
 */
#include <signal.h>
#include <stdio.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

#include "SftpClient.h"

int
main(int argc, char** argv)
{
	if (argc < 2)
		return 2;
	pid_t child = fork();
	if (child == 0) {
		alarm(20);
		if (strcmp(argv[1], "delete") == 0) {
			SftpClient* client = new SftpClient;
			delete client;
			printf("deleted, still alive\n");
		} else {
			SftpClient client;
			bool ok = client.Connect(argv[2], "user", "pw");
			printf("Connect: %d\n", ok);
		}
		fflush(stdout);
		_exit(0);
	}
	int status;
	waitpid(child, &status, 0);
	if (WIFSIGNALED(status))
		printf("child killed by signal %d\n", WTERMSIG(status));
	else
		printf("child exited %d\n", WEXITSTATUS(status));
	return 0;
}
