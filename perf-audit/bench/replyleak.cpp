/* replyleak: synchronous BMessage round trips per second to a local BLooper,
   before and after 4 sends whose reply times out (the looper ignores them).
   Each timed-out send used to keep its cached reply port slot for good.
   Then a slow send runs while the main thread looks at the team's ports:
   "tmp_reply_port" is a port made for one send, "tmp_rport*" a cached one. */
#include <Looper.h>
#include <Message.h>
#include <Messenger.h>
#include <OS.h>
#include <stdio.h>
#include <string.h>

class Echo : public BLooper {
public:
	Echo() : BLooper("echo") {}
	virtual void MessageReceived(BMessage* m)
	{
		if (m->what == 'ping') { BMessage r('pong'); m->SendReply(&r); }
		else if (m->what == 'slow') { snooze(300000); BMessage r('pong'); m->SendReply(&r); }
		else if (m->what == 'drop') snooze(20000);	// no reply until it is too late
		else BLooper::MessageReceived(m);
	}
};

static BMessenger sTo;

static double rate()
{
	long n = 0; bigtime_t end = system_time() + 2000000;
	while (system_time() < end) { BMessage m('ping'), r; if (sTo.SendMessage(&m, &r) != B_OK) { printf("ping failed\n"); return 0; } n++; }
	return n / 2.0;
}

static int32 slowSender(void*) { BMessage m('slow'), r; sTo.SendMessage(&m, &r); return 0; }

static void portsInUse(const char* when)
{
	thread_id t = spawn_thread(slowSender, "slow", B_NORMAL_PRIORITY, NULL); resume_thread(t);
	snooze(100000);
	int32 cookie = 0, oneShot = 0; port_info info;
	while (get_next_port_info(B_CURRENT_TEAM, &cookie, &info) == B_OK)
		if (!strcmp(info.name, "tmp_reply_port")) oneShot++;
	printf("replyleak: %s: slow send waits on %s\n", when, oneShot ? "a port made for it (cache exhausted)" : "a cached reply port");
	status_t s; wait_for_thread(t, &s);
}

int main()
{
	Echo* e = new Echo(); e->Run(); sTo = BMessenger(e);
	portsInUse("before timeouts");
	printf("replyleak: before timeouts: %.0f round trips/s\n", rate());
	for (int i = 0; i < 4; i++) { BMessage m('drop'), r; status_t s = sTo.SendMessage(&m, &r, B_INFINITE_TIMEOUT, 1000); printf("  timed-out send %d: %s\n", i, strerror(s)); snooze(50000); }
	portsInUse("after 4 timeouts");
	printf("replyleak: after 4 timeouts: %.0f round trips/s\n", rate());
	e->Lock(); e->Quit(); return 0;
}
