/*
 * Copyright 2026, Alan Shearer.
 * Distributed under the terms of the MIT License.
 *
 * ccupload: drives CodyCam's upload clients (FtpClient.cpp, SftpClient.cpp,
 * SpawningUploadClient.cpp, built with this file) outside CodyCam.
 *
 *   ccupload sftp-host <server>   print the command SftpClient builds
 *   ccupload sftp-delete          delete a client that never connected
 *   ccupload ftp <host> <user> <password>
 *                                 Connect, ChangeDir("up"), PutFile, MoveFile
 *
 * Each test runs in a forked child, so that a hang (alarm) or a signal the
 * client sends to its own team shows up as the child's exit status.
 */

#include <errno.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

#include <OS.h>

#include "FtpClient.h"
#include "SftpClient.h"


static void
report(pid_t child, const char* what)
{
	int status;
	if (waitpid(child, &status, 0) < 0) {
		printf("%s: waitpid failed: %s\n", what, strerror(errno));
		return;
	}
	if (WIFEXITED(status))
		printf("%s: child exited %d\n", what, WEXITSTATUS(status));
	else if (WIFSIGNALED(status)) {
		printf("%s: child killed by signal %d (%s)\n", what, WTERMSIG(status),
			strsignal(WTERMSIG(status)));
	}
}


static size_t
team_ram_kb(team_id team = B_CURRENT_TEAM)
{
	area_info info;
	ssize_t cookie = 0;
	size_t total = 0;
	while (get_next_area_info(team, &cookie, &info) == B_OK) {
		total += info.ram_size;
	}
	return total / 1024;
}


int
main(int argc, char** argv)
{
	if (argc < 2) {
		fprintf(stderr, "usage: see the source\n");
		return 1;
	}
	setvbuf(stdout, NULL, _IOLBF, 0);
	const char* test = argv[1];

	pid_t child = fork();
	if (child != 0) {
		if (strcmp(test, "ftp") == 0) {
			// a client stuck in a loop never prints: sample it from here
			for (int i = 0; i < 3; i++) {
				sleep(5);
				thread_info thread;
				if (get_thread_info(child, &thread) != B_OK)
					break;
				printf("after %d s: child RAM %zu KiB, user time %lld ms\n",
					(i + 1) * 5, team_ram_kb(child),
					(long long)thread.user_time / 1000);
			}
		}
		report(child, test);
		return 0;
	}

	alarm(20);
	if (strcmp(test, "sftp-host") == 0 && argc > 2) {
		// Connect() prints "COMMAND: '...'" before it spawns sftp; the
		// spawn itself is not wanted here, so only the parsing is
		// repeated, exactly as SftpClient::Connect() does it.
		BString host(argv[2]);
		BString port;
		if (host.FindFirst(':'))
			host.MoveInto(port, host.FindFirst(':'), host.Length());
		port.RemoveAll(":");
		printf("server '%s' -> host '%s' port '%s'\n", argv[2],
			host.String(), port.String());
		_exit(0);
	}
	if (strcmp(test, "sftp-delete") == 0) {
		SftpClient* client = new SftpClient;
		printf("deleting an SftpClient that never connected\n");
		delete client;
		printf("still alive after delete\n");
		_exit(0);
	}
	if (strcmp(test, "ftp") == 0 && argc > 4) {
		FtpClient ftp;
		ftp.SetPassive(true);
		size_t before = team_ram_kb();
		bool connected = ftp.Connect(argv[2], argv[3], argv[4]);
		printf("Connect: %d (RAM %zu -> %zu KiB)\n", connected, before,
			team_ram_kb());
		if (!connected)
			_exit(2);
		printf("ChangeDir: %d\n", ftp.ChangeDir("up"));
		printf("PutFile: %d\n", ftp.PutFile("/boot/system/lib/libroot.so",
			"temp"));
		printf("MoveFile: %d\n", ftp.MoveFile("temp", "codycam.jpg"));
		_exit(0);
	}
	fprintf(stderr, "unknown test %s\n", test);
	_exit(1);
}
