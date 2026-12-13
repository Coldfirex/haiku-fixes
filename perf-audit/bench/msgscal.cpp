/* msgscal [maxpairs] [seconds] [-p]: N client threads each send synchronous
   BMessages (with a small int32 + string payload) to their own BLooper and
   wait for the reply. Threads of one team, or one process per pair with -p.
   Prints total round trips/s. */
#include <Looper.h>
#include <Message.h>
#include <Messenger.h>
#include <OS.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

class Echo : public BLooper {
public:
	Echo() : BLooper("echo") {}
	virtual void MessageReceived(BMessage* m)
	{
		if (m->what == 'ping') { BMessage r('pong'); r.AddInt32("n", m->GetInt32("n", 0)); m->SendReply(&r); }
		else BLooper::MessageReceived(m);
	}
};

static volatile int sStop; static bigtime_t sSeconds;
struct Arg { long count; };

static int32 client(void* a)
{
	Echo* e = new Echo(); e->Run(); BMessenger to(e); long n = 0;
	while (!sStop) { BMessage m('ping'); m.AddInt32("n", n); m.AddString("s", "payload"); BMessage r;
		if (to.SendMessage(&m, &r) != B_OK || r.what != 'pong') { printf("send failed\n"); break; } n++; }
	e->Lock(); e->Quit(); ((Arg*)a)->count = n; return 0;
}

int main(int c, char** v)
{
	int max = c > 1 ? atoi(v[1]) : 8; sSeconds = (c > 2 ? atoi(v[2]) : 3) * 1000000LL; bool procs = c > 3 && !strcmp(v[3], "-p");
	for (int n = 1; n <= max; n *= 2) {
		long total = 0;
		if (procs) {
			int fds[2]; pipe(fds); pid_t pid[8];
			for (int i = 0; i < n; i++) if (!(pid[i] = fork())) { Arg a = { 0 }; thread_id t = spawn_thread(client, "c", B_NORMAL_PRIORITY, &a); resume_thread(t); snooze(sSeconds); sStop = 1; status_t s; wait_for_thread(t, &s); write(fds[1], &a.count, sizeof(long)); _exit(0); }
			for (int i = 0; i < n; i++) { long x; read(fds[0], &x, sizeof(x)); total += x; waitpid(pid[i], NULL, 0); }
			close(fds[0]); close(fds[1]);
		} else {
			sStop = 0; Arg a[8]; thread_id t[8];
			for (int i = 0; i < n; i++) { a[i].count = 0; t[i] = spawn_thread(client, "c", B_NORMAL_PRIORITY, &a[i]); resume_thread(t[i]); }
			snooze(sSeconds); sStop = 1;
			for (int i = 0; i < n; i++) { status_t s; wait_for_thread(t[i], &s); total += a[i].count; }
		}
		printf("msgscal %s %d pairs: %.0f round trips/s total, %.0f per pair\n", procs ? "procs  " : "threads", n, total / (sSeconds / 1e6), total / (sSeconds / 1e6) / n);
		fflush(stdout);
	}
	return 0;
}
