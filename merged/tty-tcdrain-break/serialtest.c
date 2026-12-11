/*
 * Copyright 2026, Alan Shearer, sakison@gmail.com.
 * SPDX-License-Identifier: MIT
 */

/*	serialtest [device]: tcsendbreak(), tcdrain() and tcflush() on a serial
	port (default /dev/ports/pc_serial0), with their results and how long
	they take, and that the port still takes data afterwards. For the PR 1078
	review: run with the stock and with the patched generic tty module.
*/

#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <termios.h>
#include <unistd.h>

#include <OS.h>


static int sFailures;


static void
report(const char* what, int result, int error, bigtime_t start)
{
	printf("%-34s -> %d%s%s (%lld us)\n", what, result,
		result != 0 ? ", " : "", result != 0 ? strerror(error) : "",
		(long long)(system_time() - start));
}


static void
check_write(int fd, const char* when)
{
	static const char kData[] = "0123456789abcdefghijklmnopqrstuvwxyz\r\n";
	bigtime_t start = system_time();
	ssize_t written = write(fd, kData, sizeof(kData) - 1);
	printf("%-34s -> %zd of %zu bytes (%lld us)\n", when, written,
		sizeof(kData) - 1, (long long)(system_time() - start));
	if (written != (ssize_t)sizeof(kData) - 1)
		sFailures++;
}


int
main(int argc, char** argv)
{
	const char* device = argc > 1 ? argv[1] : "/dev/ports/pc_serial0";
	int fd = open(device, O_RDWR | O_NOCTTY | O_NONBLOCK);
	if (fd < 0) {
		printf("open %s: %s\n", device, strerror(errno));
		return 2;
	}
	// Blocking from here on, 9600 8N1, no flow control, raw.
	fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) & ~O_NONBLOCK);
	struct termios termios;
	if (tcgetattr(fd, &termios) != 0) {
		printf("tcgetattr: %s\n", strerror(errno));
		return 2;
	}
	cfmakeraw(&termios);
	cfsetispeed(&termios, B9600);
	cfsetospeed(&termios, B9600);
	termios.c_cflag |= CLOCAL | CREAD;
	termios.c_cflag &= ~CRTSCTS;
	tcsetattr(fd, TCSANOW, &termios);
	printf("device %s\n", device);

	check_write(fd, "write before");

	bigtime_t start = system_time();
	int result = tcdrain(fd);
	report("tcdrain()", result, errno, start);
	if (result != 0)
		sFailures++;
	check_write(fd, "write after tcdrain");

	start = system_time();
	result = tcsendbreak(fd, 0);
	report("tcsendbreak(0)", result, errno, start);
	if (result != 0)
		sFailures++;
	check_write(fd, "write after tcsendbreak");

	static const struct { int selector; const char* name; } kFlushes[] = {
		{ TCIFLUSH, "tcflush(TCIFLUSH)" },
		{ TCOFLUSH, "tcflush(TCOFLUSH)" },
		{ TCIOFLUSH, "tcflush(TCIOFLUSH)" },
	};
	for (size_t i = 0; i < sizeof(kFlushes) / sizeof(kFlushes[0]); i++) {
		start = system_time();
		result = tcflush(fd, kFlushes[i].selector);
		report(kFlushes[i].name, result, errno, start);
		if (result != 0)
			sFailures++;
	}
	start = system_time();
	result = tcflush(fd, 42);
	report("tcflush(42) (invalid, want EINVAL)", result, errno, start);
	check_write(fd, "write after tcflush");

	start = system_time();
	result = tcdrain(fd);
	report("tcdrain() again", result, errno, start);

	close(fd);
	printf("%d failure(s)\n", sFailures);
	return sFailures == 0 ? 0 : 1;
}
