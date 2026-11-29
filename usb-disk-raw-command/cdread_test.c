/* Reads audio frames with READ CD (0xBE) through B_RAW_DEVICE_COMMAND and
 * reports errors, speed and a checksum, to compare chunk sizes.
 * Build on RenkuOS:  gcc -o cdread_test cdread_test.c
 * Run:  ./cdread_test <raw device> [start frame] [frames] [chunk frames]
 * Defaults: start 0, 9000 frames (2 min), chunk 6 (what cdda uses).
 * 27 frames (63504 bytes) is the most that fits in the 64 KiB cap.
 * Run it twice with the same arguments: the checksums should match.
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <time.h>
#include <fcntl.h>
#include <unistd.h>
#include <device/scsi.h>

#define FRAME_SIZE 2352

int main(int argc, char** argv)
{
	const char* dev = argc > 1 ? argv[1] : "/dev/disk/usb/0/0/raw";
	unsigned start = argc > 2 ? (unsigned)atoi(argv[2]) : 0;
	unsigned total = argc > 3 ? (unsigned)atoi(argv[3]) : 9000;
	unsigned chunk = argc > 4 ? (unsigned)atoi(argv[4]) : 6;
	if (chunk == 0 || chunk > 27) {
		fprintf(stderr, "chunk must be 1..27\n");
		return 1;
	}

	int fd = open(dev, O_RDONLY);
	if (fd < 0) { perror("open"); return 1; }
	uint8* buf = malloc(chunk * FRAME_SIZE);
	if (buf == NULL) return 1;

	uint64_t sum = 1469598103934665603ULL;
	unsigned errors = 0, done = 0;
	struct timespec t0, t1;
	clock_gettime(CLOCK_MONOTONIC, &t0);

	while (done < total) {
		unsigned n = total - done < chunk ? total - done : chunk;
		unsigned lba = start + done;
		raw_device_command c;
		uint8 sense[32];
		memset(&c, 0, sizeof(c));
		memset(sense, 0, sizeof(sense));
		c.command[0] = 0xBE;
		c.command[1] = 0x04;	/* expected sector type: CD-DA */
		c.command[2] = lba >> 24;
		c.command[3] = lba >> 16;
		c.command[4] = lba >> 8;
		c.command[5] = lba;
		c.command[6] = n >> 16;
		c.command[7] = n >> 8;
		c.command[8] = n;
		c.command[9] = 0x10;	/* user data only */
		c.command_length = 12;
		c.flags = B_RAW_DEVICE_DATA_IN | B_RAW_DEVICE_REPORT_RESIDUAL;
		c.data = buf;
		c.data_length = n * FRAME_SIZE;
		c.sense_data = sense;
		c.sense_data_length = sizeof(sense);
		c.timeout = 30000000;

		int r = ioctl(fd, B_RAW_DEVICE_COMMAND, &c, sizeof(c));
		if (r < 0 || c.scsi_status != 0) {
			errors++;
			if (errors <= 10)
				printf("error at frame %u (len %u): ioctl=%d scsi=%u "
					"sense %x/%02x/%02x\n", lba, n, r, c.scsi_status,
					sense[2] & 0xf, sense[12], sense[13]);
			/* skip the frames, count them as zero in the checksum */
			memset(buf, 0, n * FRAME_SIZE);
		}
		for (size_t i = 0; i < n * FRAME_SIZE; i++)
			sum = (sum ^ buf[i]) * 1099511628211ULL;
		done += n;
	}

	clock_gettime(CLOCK_MONOTONIC, &t1);
	double secs = (t1.tv_sec - t0.tv_sec) + (t1.tv_nsec - t0.tv_nsec) / 1e9;
	printf("chunk=%u frames=%u errors=%u time=%.1fs speed=%.1fx "
		"checksum=%016llx\n", chunk, total, errors, secs,
		total / 75.0 / secs, (unsigned long long)sum);
	close(fd);
	return 0;
}
