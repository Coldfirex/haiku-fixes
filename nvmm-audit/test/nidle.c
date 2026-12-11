/* nidle <seconds> : one priority-1 spinning thread per CPU, so no CPU enters its idle
   (C-state) path; real work at normal priority still preempts them at once */
#include <OS.h>
#include <stdio.h>
#include <stdlib.h>
static volatile bool sStop;
static int32 spin(void *) { while (!sStop) ; return 0; }
int main(int argc, char **argv)
{
	system_info info;
	get_system_info(&info);
	for (uint32 i = 0; i < info.cpu_count; i++)
		resume_thread(spawn_thread(spin, "nidle", 1, NULL));
	printf("nidle: %u spinners at priority 1\n", (unsigned)info.cpu_count);
	snooze((bigtime_t)atoi(argv[1]) * 1000000);
	sStop = true;
	return 0;
}
