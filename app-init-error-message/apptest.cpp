/*
 * apptest: construct a BApplication and report.
 *   apptest           construct, print "constructed", exit 0
 *   apptest badsig    construct with an invalid signature (init error)
 *   apptest stay N    construct, then stay registered for N seconds
 * The binary carries B_SINGLE_LAUNCH (apptest.rdef), so a second instance
 * started while one stays gets B_ALREADY_RUNNING.
 */
#include <Application.h>

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>


int
main(int argc, char** argv)
{
	const char* signature = "application/x-vnd.claude-apptest";
	if (argc > 1 && strcmp(argv[1], "badsig") == 0)
		signature = "not-a-mime-type";

	BApplication app(signature);
	printf("constructed\n");
	fflush(stdout);

	if (argc > 2 && strcmp(argv[1], "stay") == 0)
		sleep(atoi(argv[2]));
	return 0;
}
