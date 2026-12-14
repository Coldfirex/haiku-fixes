/* appscal <mode> <procs> <seconds>: N processes, each with its own window,
 * loop an app_server operation and report total ops/s.
 * modes: frame (BScreen(window).Frame(): a server round trip, no drawing),
 *        fill  (16 FillRect 32x32 + Sync()),
 *        text  (DrawString 20 chars + Sync()),
 *        bitmap (DrawBitmap 64x64 + Sync()). */
#include <Application.h>
#include <Bitmap.h>
#include <OS.h>
#include <Screen.h>
#include <View.h>
#include <Window.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/wait.h>
#include <unistd.h>

static long run(const char* mode, int id, double secs)
{
	BApplication app("application/x-vnd.perf-appscal");
	BWindow* w = new BWindow(BRect(20 + id * 30, 40 + id * 20, 420 + id * 30, 340 + id * 20),
		"appscal", B_TITLED_WINDOW, B_NOT_RESIZABLE | B_ASYNCHRONOUS_CONTROLS);
	BView* v = new BView(w->Bounds(), "v", B_FOLLOW_ALL, B_WILL_DRAW);
	w->AddChild(v);
	w->Show();
	BBitmap bm(BRect(0, 0, 63, 63), B_RGB32);
	memset(bm.Bits(), 0x5a, bm.BitsLength());
	snooze(300000);
	bigtime_t end = system_time() + (bigtime_t)(secs * 1e6);
	long n = 0;
	w->Lock();
	while (system_time() < end) {
		if (!strcmp(mode, "frame")) {
			BScreen(w).Frame();
		} else if (!strcmp(mode, "fill")) {
			for (int i = 0; i < 16; i++) {
				v->SetHighColor(i * 15, 100, 255 - i * 15);
				v->FillRect(BRect(i * 20, (n % 8) * 30, i * 20 + 31, (n % 8) * 30 + 31));
			}
			v->Sync();
		} else if (!strcmp(mode, "text")) {
			v->DrawString("appscal 0123456789ab", BPoint(10, 20 + (n % 12) * 20));
			v->Sync();
		} else {
			v->DrawBitmap(&bm, BPoint((n % 5) * 70, (n % 4) * 70));
			v->Sync();
		}
		n++;
	}
	w->Quit();
	return n;
}

int main(int argc, char** argv)
{
	const char* mode = argc > 1 ? argv[1] : "frame";
	int procs = argc > 2 ? atoi(argv[2]) : 1;
	double secs = argc > 3 ? atof(argv[3]) : 3;
	long* counts = (long*)mmap(NULL, 4096, PROT_READ | PROT_WRITE, MAP_SHARED | MAP_ANONYMOUS, -1, 0);
	for (int i = 0; i < procs; i++) {
		if (fork() == 0) { counts[i] = run(mode, i, secs); _exit(0); }
	}
	for (int i = 0; i < procs; i++) wait(NULL);
	long total = 0;
	for (int i = 0; i < procs; i++) total += counts[i];
	printf("appscal %-6s procs %d: %.0f ops/s total, %.0f per process\n", mode, procs,
		total / secs, total / secs / procs);
	return 0;
}
