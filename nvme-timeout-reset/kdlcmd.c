/* kdlcmd "<cmd>; <cmd>; ...": run the commands in the kernel debugger and
   continue (no keyboard needed; the output goes to the syslog). */
#include <OS.h>
#include <stdio.h>
extern status_t _kern_kernel_debugger(const char* message);
int
main(int argc, char** argv)
{
	char message[1024];
	if (argc != 2) {
		fprintf(stderr, "usage: %s \"<cmd>; <cmd>\"\n", argv[0]);
		return 1;
	}
	snprintf(message, sizeof(message), "kdlcmd @!%s; continue", argv[1]);
	_kern_kernel_debugger(message);
	return 0;
}
