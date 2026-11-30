/* Sets the read speed of an optical drive (MMC SET CD SPEED, 0xBB).
 * Build on RenkuOS:  gcc -o cdspeed cdspeed.c
 * Run:  ./cdspeed /dev/disk/usb/0/0/raw 4     (4x; 1x audio = 176 kB/s)
 * Needs the usb_disk raw-command patch. Speed resets on disc change.
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <fcntl.h>
#include <unistd.h>
#include <device/scsi.h>

int main(int argc, char** argv)
{
	if (argc < 3) {
		fprintf(stderr, "usage: %s <raw device> <speed in x>\n", argv[0]);
		return 1;
	}
	int fd = open(argv[1], O_RDONLY);
	if (fd < 0) { perror("open"); return 1; }

	unsigned speed = (unsigned)atoi(argv[2]) * 176;
	uint8 cdb[12] = { 0xBB, 0, speed >> 8, speed & 0xff, 0xff, 0xff,
		0, 0, 0, 0, 0, 0 };

	raw_device_command c;
	uint8 sense[32];
	memset(&c, 0, sizeof(c));
	memset(sense, 0, sizeof(sense));
	memcpy(c.command, cdb, sizeof(cdb));
	c.command_length = sizeof(cdb);
	c.sense_data = sense;
	c.sense_data_length = sizeof(sense);
	c.timeout = 10000000;

	int r = ioctl(fd, B_RAW_DEVICE_COMMAND, &c, sizeof(c));
	printf("SET CD SPEED %ux (%u kB/s): ioctl=%d scsi=%u cam=0x%02x\n",
		(unsigned)atoi(argv[2]), speed, r, c.scsi_status, c.cam_status);
	if (c.sense_data_length >= 14)
		printf("  sense key %x asc %02x ascq %02x\n", sense[2] & 0xf,
			sense[12], sense[13]);
	close(fd);
	return r == 0 && c.scsi_status == 0 ? 0 : 1;
}
