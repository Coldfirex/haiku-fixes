/*
 * hreset: hard reset through the poke driver (port 0xcf9, then the keyboard
 * controller), with no sync: a crash for crash tests on a test machine.
 */
#include <Drivers.h>
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

#define POKE_SIGNATURE 'wltp'
enum { POKE_PORT_READ = B_DEVICE_OP_CODES_END + 1, POKE_PORT_WRITE };
typedef struct { uint32 signature; uint16 port; uint8 size; uint32 value; }
	port_io_args;

static int
out8(int fd, uint16 port, uint8 value)
{
	port_io_args a = { POKE_SIGNATURE, port, 1, value };
	return ioctl(fd, POKE_PORT_WRITE, &a, sizeof(a));
}

int
main(int argc, char** argv)
{
	if (argc != 2 || strcmp(argv[1], "--really") != 0) {
		fprintf(stderr, "usage: hreset --really (resets the machine, no sync)\n");
		return 1;
	}
	int fd = open("/dev/misc/poke", O_RDWR);
	if (fd < 0) {
		perror("/dev/misc/poke");
		return 1;
	}
	out8(fd, 0xcf9, 0x02);
	usleep(10);
	out8(fd, 0xcf9, 0x06);
	usleep(500000);
	out8(fd, 0x64, 0xfe);
	usleep(500000);
	fprintf(stderr, "still running: no reset\n");
	return 1;
}
