// user-level checks for the ActivityMonitor audit; compiled with -fno-access-control
#include <Application.h>
#include <Window.h>
#include <PopUpMenu.h>
#include <stdio.h>
#include <string.h>
#include <malloc.h>
#include "CircularBuffer.h"
#include "ActivityView.cpp"
#include "DataSource.h"
#include "SystemInfo.h"
#include "SystemInfoHandler.h"
extern const char* const dummy;
static int64 mem() {
	int64 s = 0; area_info a; ssize_t c = 0;
	while (get_next_area_info(0, &c, &a) == B_OK) s += a.ram_size;
	return s / 1024;
}
static void counts(const char* t, ActivityView* v) {
	printf("%s: sources %d, histories %d, view histories %d\n", t, (int)v->fSources.CountItems(),
		(int)v->fValues.CountItems(), (int)v->fViewValues.CountItems());
}
static int32 threads(const char* n) {
	int32 k = 0, c = 0; thread_info t;
	while (get_next_thread_info(0, &c, &t) == B_OK) if (strstr(t.name, n)) k++;
	return k;
}
int main(int argc, char** argv) {
	setbuf(stdout, NULL);
	BApplication app("application/x-vnd.test-amaudit");
	system_info si; get_system_info(&si);
	printf("CPUs %d\n", (int)si.cpu_count);

	printf("\n[1] remove graph lists\n");
	BMessage none;
	ActivityView* v = new ActivityView(BRect(0, 0, 400, 300), "v", NULL, B_FOLLOW_NONE);
	v->AddDataSource(DataSource::FindSource("Used memory"));
	v->AddDataSource(DataSource::FindSource("Threads"));
	counts("after adding 2", v);
	void* mine = v->fViewValues.ItemAt(1);
	v->RemoveDataSource(DataSource::FindSource("Used memory"));
	counts("after removing the first", v);
	printf("remaining source \"%s\" uses its own view history: %s\n", v->fSources.ItemAt(0)->Name(),
		v->fViewValues.ItemAt(0) == mine ? "yes" : "NO");
	v->RemoveAllDataSources();
	counts("after remove all", v);

	printf("\n[2] zoom drag from resolution 1\n");
	int px[] = {25, 100, 175, 200, 500, 775, 800, 825};
	for (int i = 0; i < 8; i++) {
		v->fZooming = true; v->fOriginalResolution = 1; v->fZoomPoint = BPoint(0, 0); v->fDrawResolution = 1;
		v->MouseMoved(BPoint(px[i], 0), 0, NULL);
		printf("  %d px: resolution %d\n", px[i], (int)v->fDrawResolution);
	}
	for (int i = 0; i < 8; i++) {
		v->fZooming = true; v->fOriginalResolution = 128; v->fZoomPoint = BPoint(0, 0); v->fDrawResolution = 128;
		v->MouseMoved(BPoint(px[i], 0), 0, NULL);
		printf("  from 128, %d px: resolution %d\n", px[i], (int)v->fDrawResolution);
	}

	printf("\n[3] rates when a counter goes down\n");
	SystemInfo info;
	info.fRetrievedNetwork = true; info.fBytesReceived = 50000000; info.fTime = 100000000;
	NetworkUsageDataSource net(true);
	net.NextValue(info);
	info.fTime += 100000; info.fBytesReceived += 1000;
	printf("  network, +1000 bytes in 0.1 s: %lld\n", (long long)net.NextValue(info));
	info.fTime += 100000; info.fBytesReceived = 20000000;
	int64 bad = net.NextValue(info);
	BString text; net.Print(text, bad);
	printf("  network, counter drops: %lld = \"%s\"\n", (long long)bad, text.String());
	DataHistory h(600000000LL, 100000); Scale sc(kBytePerSecondScale); h.SetScale(&sc);
	h.AddValue(1, 1000); h.AddValue(2, bad); h.AddValue(3, 1000);
	printf("  history maximum afterwards: %lld, minimum %lld\n", (long long)h.MaximumValue(), (long long)h.MinimumValue());
	PageFaultsDataSource pf; info.fSystemInfo.page_faults = 4294967000u; pf.NextValue(info);
	info.fTime += 100000; info.fSystemInfo.page_faults = 1000;
	bad = pf.NextValue(info); text = ""; pf.Print(text, bad);
	printf("  page faults wrap (+1296): %lld = \"%s\"\n", (long long)bad, text.String());

	printf("\n[4] no value range\n");
	SwapSpaceDataSource swap; swap.SetLimits(0, 0); DataHistory h2(600000000LL, 100000); h2.AddValue(1, 0);
	printf("  position with maximum 0: %f\n", v->_PositionForValue(&swap, &h2, 0));

	printf("\n[5] one CPU label\n");
	CPUFrequencyDataSource f; printf("  this machine: \"%s\" / \"%s\"\n", f.Label(), f.ShortLabel());

	printf("\n[6] order with many per-CPU entries (10 CPU usage copies)\n");
	ActivityView* o = new ActivityView(BRect(0, 0, 400, 300), "o", NULL, B_FOLLOW_NONE);
	for (int i = 0; i < 10; i++) {
		DataSource* d = DataSource::FindSource("CPU usage")->CopyForInstance(i);
		o->fSources.AddItem(d); o->fValues.AddItem(new DataHistory(600000000LL, 100000)); o->fViewValues.AddItem(new ViewHistory);
	}
	o->AddDataSource(DataSource::FindSource("Network receive") ? DataSource::FindSource("Network receive") : DataSource::SourceAt(8));
	for (int i = 0; i < o->fSources.CountItems(); i++) printf("  %d %s\n", i, o->fSources.ItemAt(i)->InternalName());

	printf("\n[7] leaks\n");
	{ CircularBuffer<int64> b(1); int64 m = mem();
	for (int i = 0; i < 1000; i++) { b.SetSize(10000 + (i & 1)); memset(b.fBuffer, 1, b.fSize * 8); }
	printf("  1000 SetSize calls of 80 kB: +%lld kB\n", (long long)(mem() - m)); }
	{ int64 m = mem();
	for (int i = 0; i < 1000; i++) { void* p = malloc(80000 + (i & 1) * 8); memset(p, 1, 80000); free(p); }
	printf("  control, 1000 malloc+free of 80 kB: +%lld kB\n", (long long)(mem() - m)); }
	{ int64 m = mem();
	for (int i = 0; i < 100; i++) {
		ActivityView* w = new ActivityView(BRect(0, 0, 400, 300), "w", NULL, B_FOLLOW_NONE);
		w->AddDataSource(DataSource::FindSource("Used memory")); w->AddDataSource(DataSource::FindSource("Threads"));
		for (int s = 0; s < 2; s++) for (int k = 0; k < 10000; k++) w->fValues.ItemAt(s)->AddValue(k, k);
		delete w;
	}
	printf("  100 views with 2 full graphs created and deleted: +%lld kB\n", (long long)(mem() - m)); }

	if (argc > 1) {
		printf("\n[8] window busy until its port is full, then the view is removed\n");
		BWindow* win = new BWindow(BRect(-900, -900, -500, -600), "amtest", B_TITLED_WINDOW, 0);
		BMessage s; s.AddInt64("refresh interval", 20000); s.AddString("source", "Used memory");
		ActivityView* a = new ActivityView(BRect(0, 0, 400, 300), "a", &s, B_FOLLOW_NONE);
		win->AddChild(a); win->Show(); snooze(1000000);
		win->Lock();
		port_info pi;
		for (int i = 0; i < 12; i++) { snooze(1000000); get_port_info(win->fMsgPort, &pi);
			printf("  %d s: %d of %d messages waiting\n", i + 1, (int)pi.queue_count, (int)pi.capacity); }
		printf("  removing the view\n"); a->RemoveSelf(); printf("  removed\n"); win->Unlock();
	}
	printf("END\n"); fflush(stdout); _exit(0);
}
