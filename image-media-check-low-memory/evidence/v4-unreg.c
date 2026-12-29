/* unregisters the disk device of an image by its file name */
#include <stdio.h>
#include <string.h>
extern int _kern_unregister_file_device(int deviceID, const char* filename);
int main(int argc, char** argv)
{
	int status = _kern_unregister_file_device(-1, argv[1]);
	printf("by name: %s\n", strerror(status));
	return status != 0;
}
