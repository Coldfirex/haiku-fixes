/* regscal: registrar throughput.
 *   regscal roster <workers> <seconds> [t]
 *     each worker loops be_roster->GetAppList(&list) + GetRunningAppInfo()
 *     (synchronous round trips to the registrar's one looper thread);
 *     workers are processes (default) or threads ("t").
 *   regscal runners <count> <interval_us> <seconds>
 *     one BLooper with <count> BMessageRunners at <interval_us>; reports
 *     messages received per second against the expected rate.
 * Build: g++ -O2 -o regscal regscal.cpp -lbe
 */
#include <Application.h>
#include <Looper.h>
#include <Message.h>
#include <MessageRunner.h>
#include <Messenger.h>
#include <OS.h>
#include <Roster.h>
#include <List.h>

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/wait.h>

static long
roster_loop(int seconds)
{
	long ops = 0;
	bigtime_t end = system_time() + seconds * 1000000LL;
	app_info info;
	while (system_time() < end) {
		BList list;
		be_roster->GetAppList(&list);
		be_roster->GetRunningAppInfo(be_app->Team(), &info);
		ops += 2;
	}
	return ops;
}

struct ThreadArg {
	int seconds;
	long ops;
};

static status_t
roster_thread(void* data)
{
	ThreadArg* arg = (ThreadArg*)data;
	arg->ops = roster_loop(arg->seconds);
	return B_OK;
}

class Counter : public BLooper {
public:
	Counter() : BLooper("counter"), fCount(0) {}
	virtual void MessageReceived(BMessage* message)
	{
		if (message->what == 'tick')
			atomic_add(&fCount, 1);
		else
			BLooper::MessageReceived(message);
	}
	int32 fCount;
};

int
main(int argc, char** argv)
{
	if (argc < 4) {
		fprintf(stderr, "usage: regscal roster <workers> <seconds> [t] | "
			"regscal runners <count> <interval_us> <seconds>\n");
		return 1;
	}

	if (strcmp(argv[1], "roster") == 0) {
		int n = atoi(argv[2]);
		int seconds = atoi(argv[3]);
		bool threads = argc > 4 && argv[4][0] == 't';
		long total = 0;
		if (threads) {
			BApplication app("application/x-vnd.perf-regscal");
			ThreadArg args[64];
			thread_id ids[64];
			for (int i = 0; i < n; i++) {
				args[i].seconds = seconds;
				ids[i] = spawn_thread(roster_thread, "roster", B_NORMAL_PRIORITY,
					&args[i]);
				resume_thread(ids[i]);
			}
			for (int i = 0; i < n; i++) {
				status_t ret;
				wait_for_thread(ids[i], &ret);
				total += args[i].ops;
			}
		} else {
			int fds[64][2];
			for (int i = 0; i < n; i++) {
				pipe(fds[i]);
				if (fork() == 0) {
					BApplication app("application/x-vnd.perf-regscal");
					long ops = roster_loop(seconds);
					write(fds[i][1], &ops, sizeof(ops));
					_exit(0);
				}
			}
			for (int i = 0; i < n; i++) {
				long ops = 0;
				read(fds[i][0], &ops, sizeof(ops));
				total += ops;
				wait(NULL);
			}
		}
		printf("regscal roster %s %d: %.0f registrar requests/s total\n",
			threads ? "threads" : "procs", n, (double)total / seconds);
		return 0;
	}

	if (strcmp(argv[1], "runners") == 0 && argc > 4) {
		int count = atoi(argv[2]);
		bigtime_t interval = atoll(argv[3]);
		int seconds = atoi(argv[4]);
		BApplication app("application/x-vnd.perf-regscal");
		Counter* counter = new Counter;
		counter->Run();
		BMessenger target(counter);
		BMessage tick('tick');
		BMessageRunner** runners = new BMessageRunner*[count];
		bigtime_t start = system_time();
		for (int i = 0; i < count; i++)
			runners[i] = new BMessageRunner(target, &tick, interval);
		bigtime_t created = system_time() - start;
		atomic_set(&counter->fCount, 0);
		snooze(seconds * 1000000LL);
		int32 got = atomic_get(&counter->fCount);
		start = system_time();
		for (int i = 0; i < count; i++)
			delete runners[i];
		bigtime_t deleted = system_time() - start;
		double expected = (double)count * 1000000.0 / interval;
		printf("regscal runners %d x %lld us: %.0f msgs/s (expected %.0f, "
			"%.0f%%); create %.1f us/runner, delete %.1f us/runner\n", count,
			(long long)interval, (double)got / seconds, expected,
			100.0 * got / seconds / expected, (double)created / count,
			(double)deleted / count);
		counter->Lock();
		counter->Quit();
		return 0;
	}
	return 1;
}
