/*
 * Copyright 2026, Alan Shearer, sakison@gmail.com.
 * SPDX-License-Identifier: MIT
 */

/*	pwr FILE MODE [WRITERS] [LINES]: writers append numbered 32-byte lines to
	one file at the same time, then every line is checked.

	MODE
	  shared        one descriptor, inherited by forked writers, no O_APPEND
	  shared-append one descriptor with O_APPEND, inherited by forked writers
	  open-append   each forked writer opens the file itself with O_APPEND
	  threads       one descriptor without O_APPEND, shared by threads

	POSIX.1-2017 XSH 2.9.7: write() is atomic with regard to the file offset;
	with O_APPEND the offset is set to the end before each write with nothing
	in between. In every mode all lines must be in the file, each once.
*/

#include <fcntl.h>
#include <pthread.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>


static const char* sPath;
static int sFile;
static int sLines = 20000;


static void
write_lines(int fd, int writer)
{
	char line[33];
	for (int n = 0; n < sLines; n++) {
		snprintf(line, sizeof(line), "w%02d n%07d xxxxxxxxxxxxxxxxxx\n", writer,
			n);
		if (write(fd, line, 32) != 32) {
			perror("write");
			_exit(2);
		}
	}
}


static void*
thread_writer(void* writer)
{
	write_lines(sFile, (int)(long)writer);
	return NULL;
}


int
main(int argc, char** argv)
{
	if (argc < 3) {
		fprintf(stderr, "usage: %s FILE shared|shared-append|open-append|"
			"threads [WRITERS] [LINES]\n", argv[0]);
		return 2;
	}
	sPath = argv[1];
	const char* mode = argv[2];
	int writers = argc > 3 ? atoi(argv[3]) : 6;
	if (argc > 4)
		sLines = atoi(argv[4]);
	if (writers < 1 || writers > 99 || sLines < 1)
		return 2;

	bool append = strcmp(mode, "shared-append") == 0;
	sFile = open(sPath, O_CREAT | O_TRUNC | O_RDWR | (append ? O_APPEND : 0),
		0644);
	if (sFile < 0) {
		perror("open");
		return 2;
	}

	if (strcmp(mode, "threads") == 0) {
		pthread_t threads[99];
		for (int i = 0; i < writers; i++)
			pthread_create(&threads[i], NULL, thread_writer, (void*)(long)i);
		for (int i = 0; i < writers; i++)
			pthread_join(threads[i], NULL);
	} else {
		bool reopen = strcmp(mode, "open-append") == 0;
		if (!reopen && !append && strcmp(mode, "shared") != 0) {
			fprintf(stderr, "unknown mode %s\n", mode);
			return 2;
		}
		for (int i = 0; i < writers; i++) {
			if (fork() == 0) {
				int fd = sFile;
				if (reopen) {
					fd = open(sPath, O_WRONLY | O_APPEND);
					if (fd < 0) {
						perror("open");
						_exit(2);
					}
				}
				write_lines(fd, i);
				_exit(0);
			}
		}
		while (wait(NULL) > 0)
			;
	}

	// check: every line once, nothing else
	struct stat st;
	fstat(sFile, &st);
	char* seen = (char*)calloc((size_t)writers * sLines, 1);
	FILE* file = fopen(sPath, "r");
	char line[64];
	long good = 0, bad = 0, twice = 0;
	while (fgets(line, sizeof(line), file) != NULL) {
		int writer, n;
		if (strlen(line) != 32 || sscanf(line, "w%2d n%7d", &writer, &n) != 2
			|| writer < 0 || writer >= writers || n < 0 || n >= sLines) {
			bad++;
			continue;
		}
		if (seen[writer * sLines + n]++)
			twice++;
		else
			good++;
	}
	fclose(file);
	long expected = (long)writers * sLines;
	printf("%s: %ld of %ld lines, %ld bad, %ld twice, size %lld (want %ld)\n",
		mode, good, expected, bad, twice, (long long)st.st_size, expected * 32);
	return good == expected && bad == 0 && twice == 0
		&& st.st_size == expected * 32 ? 0 : 1;
}
