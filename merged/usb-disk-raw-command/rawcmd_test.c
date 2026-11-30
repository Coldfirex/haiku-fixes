/* Checks B_RAW_DEVICE_COMMAND on a drive. Build on RenkuOS:
 *   gcc -o rawcmd_test rawcmd_test.c
 * Run:  ./rawcmd_test /dev/disk/usb/0/0/raw
 */
#include <stdio.h>
#include <string.h>
#include <fcntl.h>
#include <unistd.h>
#include <device/scsi.h>

static int run(int fd, const char* name, const uint8* cdb, int cdbLen,
	void* data, size_t dataLen)
{
	raw_device_command c;
	uint8 sense[32];
	memset(&c, 0, sizeof(c));
	memcpy(c.command, cdb, cdbLen);
	c.command_length = cdbLen;
	c.flags = B_RAW_DEVICE_DATA_IN | B_RAW_DEVICE_REPORT_RESIDUAL;
	c.data = data;
	c.data_length = dataLen;
	c.sense_data = sense;
	c.sense_data_length = sizeof(sense);
	c.timeout = 10000000;
	memset(sense, 0, sizeof(sense));
	int r = ioctl(fd, B_RAW_DEVICE_COMMAND, &c, sizeof(c));
	printf("%s: ioctl=%d scsi=%u cam=0x%02x data=%zu sense=%zu\n", name, r,
		c.scsi_status, c.cam_status, c.data_length, c.sense_data_length);
	if (c.sense_data_length >= 14)
		printf("  sense key %x asc %02x ascq %02x\n", sense[2] & 0xf,
			sense[12], sense[13]);
	return r;
}

int main(int argc, char** argv)
{
	int fd = open(argc > 1 ? argv[1] : "/dev/disk/usb/0/0/raw", O_RDONLY);
	if (fd < 0) { perror("open"); return 1; }

	uint8 buf[256];
	uint8 inquiry[6] = { 0x12, 0, 0, 0, 36, 0 };
	if (run(fd, "INQUIRY", inquiry, 6, buf, 36) == 0)
		printf("  %.8s %.16s\n", buf + 8, buf + 16);

	/* READ DVD STRUCTURE, format 0x01 (copyright) */
	uint8 dvd[12] = { 0xAD, 0, 0, 0, 0, 0, 0, 0x01, 0, 8, 0, 0 };
	if (run(fd, "READ DVD STRUCTURE", dvd, 12, buf, 8) == 0)
		printf("  CPST=%u region=0x%02x\n", buf[4], buf[5]);

	/* deliberately invalid opcode: expect CHECK CONDITION + sense */
	uint8 bad[6] = { 0xFF, 0, 0, 0, 0, 0 };
	run(fd, "invalid opcode", bad, 6, buf, 0);
	close(fd);
	return 0;
}
