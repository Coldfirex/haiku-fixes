// checks for the items of the ActivityMonitor audit that were found by reading
#include <PopUpMenu.h>
static int gMenusMade = 0, gMenusGone = 0;
static BPopUpMenu* gMenu = NULL;
class CountedMenu : public BPopUpMenu {
public:
	CountedMenu(const char* n, bool a, bool b) : BPopUpMenu(n, a, b) { gMenusMade++; gMenu = this; }
	virtual ~CountedMenu() { gMenusGone++; }
};
#include <Application.h>
#include <Window.h>
#include <Bitmap.h>
#include <File.h>
#include <FindDirectory.h>
#include <Path.h>
#include <MediaRoster.h>
#include <WindowInfo.h>
#include <unistd.h>
#include <stdio.h>
#include <string.h>
#define BPopUpMenu CountedMenu
#include "ActivityView.cpp"
#undef BPopUpMenu
#include "SettingsWindow.h"

class NamedSource : public DataSource {
public:
	NamedSource(const char* name, const char* internal) : fN(name), fI(internal) {}
	virtual DataSource* Copy() const { return new NamedSource(fN, fI); }
	virtual const char* Name() const { return fN; }
	virtual const char* InternalName() const { return fI; }
	const char* fN; const char* fI;
};
class RenamedSource : public UsedMemoryDataSource {
public:
	virtual DataSource* Copy() const { return new RenamedSource(*this); }
	virtual const char* Name() const { return "Gebrauchter Speicher"; }
};
static int gFailed = 0;
static void check(const char* what, bool ok) { printf("  %s: %s\n", ok ? "PASS" : "FAIL", what); if (!ok) gFailed++; }
static BWindow* find(const char* title) {
	for (int32 i = 0; i < be_app->CountWindows(); i++) {
		BWindow* w = be_app->WindowAt(i);
		if (w != NULL && !strcmp(w->Title(), title)) return w;
	}
	return NULL;
}
static int32 thread(void*) {
	printf("[9] label with one CPU\n");
	{ setenv("ONE_CPU", "1", 1); CPUFrequencyDataSource f; printf("  \"%s\"\n", f.Label());
	check("label is CPU speed", !strcmp(f.Label(), "CPU speed")); unsetenv("ONE_CPU"); }

	printf("[10] scale of two CPUs at 3 GHz and 2 GHz\n");
	{ SystemInfo info; delete[] info.fCPUInfos; info.fCPUInfos = new cpu_info[2];
	memset(info.fCPUInfos, 0, 2 * sizeof(cpu_info)); info.fSystemInfo.cpu_count = 2;
	info.fCPUInfos[0].current_frequency = 3000000000ULL; info.fCPUInfos[1].current_frequency = 2000000000ULL;
	CPUFrequencyDataSource a; a._SetCPU(0); CPUFrequencyDataSource b; b._SetCPU(1);
	int64 x = a.NextValue(info), y = b.NextValue(info);
	printf("  values %lld %lld, maxima %lld %lld\n", (long long)x, (long long)y, (long long)a.Maximum(), (long long)b.Maximum());
	check("same maximum", a.Maximum() == b.Maximum()); check("values kept", x == 3000000000LL && y == 2000000000LL); }

	BWindow* win = new BWindow(BRect(50, 50, 450, 350), "amtest", B_TITLED_WINDOW, 0);
	BMessage s; s.AddInt64("refresh interval", 50000); s.AddString("source", "Temperature");
	BMessage plain; plain.AddInt64("refresh interval", 50000);
	ActivityView* v = new ActivityView(BRect(0, 0, 400, 300), "a", &plain, B_FOLLOW_NONE);
	BView* top = new BView(BRect(0, 0, 400, 300), "top", B_FOLLOW_ALL, B_WILL_DRAW); top->SetViewUIColor(B_PANEL_BACKGROUND_COLOR); win->AddChild(top); top->AddChild(v); win->Show(); snooze(1500000);

	printf("[11] media nodes\n");
	{ live_node_info nodes[64]; int32 n = 64; status_t st = BMediaRoster::Roster()->GetLiveNodes(nodes, &n);
	printf("  roster: %s, %d nodes; app: %d\n", strerror(st), (int)n, (int)v->fSystemInfoHandler->MediaNodes());
	check("same count as the roster", st == B_OK && n == (int32)v->fSystemInfoHandler->MediaNodes());
	win->Lock(); uint32 before = v->fSystemInfoHandler->MediaNodes();
	BMessage m(B_MEDIA_NODE_CREATED); m.AddInt32("media_node_id", 900001); m.AddInt32("media_node_id", 900002); m.AddInt32("media_node_id", 900003);
	v->fSystemInfoHandler->MessageReceived(&m); uint32 mid = v->fSystemInfoHandler->MediaNodes();
	BMessage d(B_MEDIA_NODE_DELETED); d.AddInt32("media_node_id", 900001); d.AddInt32("media_node_id", 900002); d.AddInt32("media_node_id", 900003);
	v->fSystemInfoHandler->MessageReceived(&d); win->Unlock();
	printf("  three added in one message: %d -> %d, removed: %d\n", (int)before, (int)mid, (int)v->fSystemInfoHandler->MediaNodes());
	check("three counted", mid == before + 3); check("three removed", v->fSystemInfoHandler->MediaNodes() == before); }

	printf("[12] right-click menu\n");
	for (int i = 0; i < 3; i++) {
		BPoint where(100, 50); win->Lock(); BPoint screen = v->ConvertToScreen(where); win->Unlock();
		BMessage down(B_MOUSE_DOWN); down.AddInt64("when", system_time()); down.AddPoint("where", where); down.AddPoint("screen_where", screen);
		down.AddPoint("be:view_where", where); down.AddInt32("buttons", B_SECONDARY_MOUSE_BUTTON); down.AddInt32("modifiers", 0); down.AddInt32("clicks", 1);
		BMessenger(v).SendMessage(&down); snooze(900000);
		BMessage key(B_KEY_DOWN); key.AddInt64("when", system_time()); key.AddInt32("key", 1); key.AddInt32("modifiers", 0); key.AddInt32("raw_char", 27);
		key.AddInt8("byte", 27); key.AddString("bytes", "\x1b"); if (gMenusMade == i + 1) BMessenger(gMenu).SendMessage(&key);
		snooze(1500000);
	}
	printf("  opened %d, deleted %d\n", gMenusMade, gMenusGone); check("menus deleted", gMenusMade == 3 && gMenusGone == 3);

	printf("[13] sensor that cannot be read\n");
	{ SystemInfo info; ThermalDataSource t(0); int64 bad = t.NextValue(info);
	DataHistory h(600000000LL, 1000); for (int i = 1; i <= 40; i++) h.AddValue(i * 1000, i >= 15 && i < 25 ? bad : 50000000);
	ViewHistory vh; vh.Update(&h, 10, 4, 40000, 3000, 1000); int low = 0, good = 0;
	for (int i = 0; i < 10; i++) { int64 x = vh.ValueAt(i); if (x == 50000000) good++; else if (x >= 0) low++; }
	printf("  value %lld; zoomed out: %d right, %d wrong temperatures\n", (long long)bad, good, low);
	check("no wrong temperatures", low == 0 && good > 3);
	win->Lock(); v->AddDataSource(t.CountInstances() > 0 ? &t : &t); 
	int64 none = v->fSources.CountItems(); win->Unlock(); printf("  %d temperature graphs in the view\n", (int)none);
	snooze(1500000); win->Lock(); v->Draw(v->Bounds());
	if (none > 0) { rgb_color c = v->fSources.ItemAt(0)->Color(); DataHistory* dh = v->fValues.ItemAt(0);
	int64 last = dh->ValueAt(dh->End()); int px = 0; if (v->fOffscreen != NULL) { uint8* b = (uint8*)v->fOffscreen->Bits();
	for (int32 i = 0; i < v->fOffscreen->BitsLength(); i += 4) if (b[i] == c.blue && b[i+1] == c.green && b[i+2] == c.red) px++; }
	printf("  last value %lld, %d line pixels drawn\n", (long long)last, px);
	if (bad <= 0) check("failed reading is not stored as a value", last < 0); }
	win->Unlock();
	{ win->Lock(); v->fSourcesLock.Lock(); DataHistory* dh = v->fValues.ItemAt(0); bigtime_t base = system_time();
	for (int i = 0; i < 60; i++) dh->AddValue(base + i * 50000, i >= 20 && i < 40 ? bad : 50000000);
	snooze(3100000); v->Draw(v->Bounds());
	BBitmap* o = v->fOffscreen; int32 w = o->Bounds().IntegerWidth() + 1, hh = o->Bounds().IntegerHeight() + 1, bpr = o->BytesPerRow(); uint8* b = (uint8*)o->Bits();
	int runs = 0, gap = 0, maxgap = 0, cols = 0, minrow = hh, maxrow = 0; bool in = false;
	for (int32 x = 3; x < w; x++) { bool line = false; for (int32 y = 0; y < hh; y++) if (memcmp(b + y * bpr + x * 4, b + y * bpr + 8, 3) != 0) { line = true; if (y < minrow) minrow = y; if (y > maxrow) maxrow = y; }
		if (line) { cols++; if (!in) { runs++; if (cols > 1 && gap > maxgap) maxgap = gap; } gap = 0; } else gap++; in = line; }
	printf("  20 good, 20 failed, 20 good readings drawn: %d columns in %d pieces, gap %d px, rows %d-%d of %d\n", cols, runs, maxgap, minrow, maxrow, (int)hh);
	check("gap drawn for failed readings", runs == 2 && maxgap > 30 && maxrow - minrow < 6);
	v->fSourcesLock.Unlock(); win->Unlock(); win->Lock(); }
	v->RemoveAllDataSources(); win->Unlock(); }

	printf("[15] graph colors\n");
	{ RenamedSource t; BString key(t.Name()); key << " color"; printf("  older key \"%s\"\n", key.String()); rgb_color c = {1, 2, 3, 255}, o = {9, 8, 7, 255};
	BMessage n; n.AddData("Used memory color", B_RGB_COLOR_TYPE, &c, sizeof(c));
	BMessage old; old.AddData(key.String(), B_RGB_COLOR_TYPE, &o, sizeof(o));
	ActivityView* a = new ActivityView(BRect(0, 0, 99, 99), "x", NULL, B_FOLLOW_NONE);
	a->AddDataSource(&t, &old); if (a->fSources.IsEmpty()) { printf("  (unfixed code does not know the renamed source)\n"); } check("color of older settings is read", a->fSources.CountItems() == 1 && a->fSources.ItemAt(0)->Color() == o);
	BMessage out; a->SaveState(out); check("saved with the internal name", out.HasData("Used memory color", B_RGB_COLOR_TYPE) && !out.HasData(key.String(), B_RGB_COLOR_TYPE));
	a->RemoveAllDataSources(); a->AddDataSource(&t, &n); check("color is read with the internal name", a->fSources.CountItems() == 1 && a->fSources.ItemAt(0)->Color() == c);
	a->RemoveAllDataSources(); NamedSource p("Same", "Cached memory"), q("Same", "Block cache memory");
	a->RemoveAllDataSources(); a->fSources.AddItem(p.Copy()); a->fValues.AddItem(new DataHistory(600000000LL, 100000)); a->fViewValues.AddItem(new ViewHistory); check("sources with the same translation are kept apart", a->FindDataSource(&q) == NULL && a->FindDataSource(&p) != NULL); delete a; }

	printf("[16] unknown message (output between the lines is the bug)\n  ---\n");
	{ BMessage m('zzzz'); win->Lock(); v->fSystemInfoHandler->MessageReceived(&m); win->Unlock(); printf("  ---\n"); }
	win->Lock(); win->Quit();

	printf("[14] settings when saving one graph fails\n");
	BPath path; find_directory(B_USER_SETTINGS_DIRECTORY, &path); path.Append("ActivityMonitor settings");
	unlink(path.Path());
	ActivityWindow* w = new ActivityWindow(); w->Show(); snooze(500000);
	{ printf("[R] default graphs\n"); w->Lock(); while (w->ActivityViewCount() < 5) w->_AddDefaultView();
	const char* want[] = {"Used memory,Cached memory,Swap space,", "CPU usage,", "Network receive,Network send,", "CPU speed,", "CPU usage,"};
	for (int32 i = 0; i < 5; i++) { ActivityView* av = w->ActivityViewAt(i); BString names; const char* last = "";
		for (int32 k = 0; k < av->fSources.CountItems(); k++) { const char* n = av->fSources.ItemAt(k)->InternalName(); if (strcmp(n, last)) names << n << ","; last = n; }
		printf("  graph %d: %d sources: %s\n", (int)i, (int)av->fSources.CountItems(), names.String()); check("default sources", names == want[i]); }
	w->Unlock(); }
	{ BFile f(path.Path(), B_WRITE_ONLY | B_CREATE_FILE | B_ERASE_FILE); BMessage g('actm'); g.AddInt32("old", 1); g.Flatten(&f); }
	w->Lock(); status_t st = w->_SaveSettings(); w->Unlock();
	{ BFile f(path.Path(), B_READ_ONLY); off_t size = -1; f.GetSize(&size); BMessage g; status_t u = g.Unflatten(&f);
#ifdef FAILSAVE
	printf("  save returned %d, file has %d bytes\n", (int)st, (int)size); check("old settings are still there", u == B_OK && g.HasInt32("old"));
#else
	printf("  save returned %d, file has %d bytes\n", (int)st, (int)size); check("new settings are complete", st == B_OK && u == B_OK && g.HasMessage("activity view", 1) && !g.HasInt32("old"));
#endif
	}

	printf("[5] settings window\n");
	w->Lock(); w->_SetAlwaysOnTop(true); w->Unlock(); w->PostMessage('shst'); snooze(800000);
	BWindow* sw = find("Settings");
	if (sw == NULL) check("settings window found", false); else {
		printf("  always on top, opened: feel %d (modal all is %d, floating all %d, floating app %d)\n", (int)sw->Feel(), B_MODAL_ALL_WINDOW_FEEL, B_FLOATING_ALL_WINDOW_FEEL, B_FLOATING_APP_WINDOW_FEEL);
		check("not modal", sw->Feel() == B_FLOATING_ALL_WINDOW_FEEL);
		for (int r = 0; r < 2; r++) { BWindow* act = r == 0 ? (BWindow*)w : sw; act->Lock(); act->Activate(); act->Unlock(); snooze(500000);
			int32* t = NULL; int32 c = 0; int32 pw = -1, ps = -1; status_t gs = BPrivate::get_window_order(0, &t, &c);
			for (int32 i = 0; i < c; i++) { client_window_info* wi = get_window_info(t[i]); if (wi == NULL) continue;
				if (wi->team == getpid()) { if (strstr(wi->name, "Settings")) ps = i; else if (strstr(wi->name, "ActivityMonitor")) pw = i; } free(wi); }
			printf("  after activating the %s window (%d, %d windows; 0 is the front): main at %d, settings at %d\n", r == 0 ? "main" : "settings", (int)gs, (int)c, (int)pw, (int)ps); free(t); }
		w->Lock(); w->_SetAlwaysOnTop(false); w->Unlock(); snooze(500000);
		check("normal again after turning it off", sw->Feel() == B_FLOATING_APP_WINDOW_FEEL);
		w->Lock(); w->_SetAlwaysOnTop(true); w->Unlock(); snooze(500000);
		check("not modal after turning it on again", sw->Feel() == B_FLOATING_ALL_WINDOW_FEEL);
	}
	printf("failed checks: %d\nEND\n", gFailed); fflush(stdout); _exit(0);
}
int main() {
	setbuf(stdout, NULL);
	BApplication app("application/x-vnd.test-amaudit2");
	resume_thread(spawn_thread(thread, "test", B_NORMAL_PRIORITY, NULL));
	app.Run();
}
