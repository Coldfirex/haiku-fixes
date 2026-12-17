#include <OS.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
static int32 sleeper(void* d) { acquire_sem((sem_id)(addr_t)d); snooze(3000); return 0; }
static thread_id inner; static status_t got; static bigtime_t took; static sem_id start;
static int32 middle(void* d) { status_t r; acquire_sem(start); bigtime_t t = system_time();
	got = wait_for_thread(inner, &r); took = system_time() - t; return 0; }
int main(void) { int i, bad = 0; status_t r;
	for (i = 0; i < 3000; i++) {
		sem_id hold = create_sem(0, "hold"); start = create_sem(0, "start"); got = 12345;
		inner = spawn_thread(sleeper, "sleeper", 10, (void*)(addr_t)hold); resume_thread(inner);
		thread_id m = spawn_thread(middle, "middle", 10, NULL); resume_thread(m);
		if (rand() % 2) snooze(rand() % 200);
		delete_sem(start); delete_sem(hold);
		wait_for_thread(m, &r);
		if (got != B_OK) { if (bad++ < 5) printf("round %d: wait_for_thread: %s after %lld us\n", i, strerror(got), took); }
		snooze(4000);
	}
	printf("%d of %d waits returned early\n", bad, i); return 0; }
