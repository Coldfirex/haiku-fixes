// driver for the Time preferences app
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <time.h>
#include <OS.h>
#include <Application.h>
#include <Message.h>
#include <Messenger.h>
#include <Point.h>
#include <String.h>
#include <View.h>
#define SIG "application/x-vnd.Haiku-Time"
static BMessenger app;
static status_t Ask(BMessage& m, BMessage& r) { r.MakeEmpty(); return app.SendMessage(&m, &r, 5000000, 5000000); }
static void Spec(BMessage& m, const char* v) { if (v) m.AddSpecifier("View", v); m.AddSpecifier("Window", (int32)0); }
static bool Target(const char* v, BMessenger& out)
{
	BMessage m(B_GET_PROPERTY), r; m.AddSpecifier("Messenger"); Spec(m, v);
	if (Ask(m, r) != B_OK || r.FindMessenger("result", &out) != B_OK) { printf("no messenger for %s\n", v ? v : "window"); return false; }
	return true;
}
static void Get(const char* v, const char* p)
{
	BMessage m(B_GET_PROPERTY), r; m.AddSpecifier(p); Spec(m, v);
	if (Ask(m, r) != B_OK) { printf("%s.%s: no answer\n", v, p); return; }
	const char* s; bool b; int32 i; float f;
	printf("%s.%s=", v, p);
	if (r.FindString("result", &s) == B_OK) printf("'%s'\n", s);
	else if (r.FindBool("result", &b) == B_OK) printf("%s\n", b ? "true" : "false");
	else if (r.FindInt32("result", &i) == B_OK) printf("%d\n", (int)i);
	else if (r.FindFloat("result", &f) == B_OK) printf("%g\n", f);
	else { printf("?\n"); r.PrintToStream(); }
}
static void Clock(const char* tag)
{
	double base = (double)(real_time_clock_usecs() - system_time()) / 1e6, old = base;
	FILE* f = fopen("/tmp/tt.base", "r"); if (f) { if (fscanf(f, "%lf", &old) != 1) old = base; fclose(f); }
	else { f = fopen("/tmp/tt.base", "w"); fprintf(f, "%.6f", base); fclose(f); }
	time_t t = time(NULL); char b[64]; struct tm g; gmtime_r(&t, &g); strftime(b, sizeof(b), "%Y-%m-%d %H:%M:%S", &g);
	printf("[%s] UTC %s  shift since mark %+.3f s\n", tag, b, base - old);
}
int main(int c, char** a)
{
	BApplication me("application/x-vnd.timeaudit-tt");
	const char* k = c > 1 ? a[1] : "";
	if (!strcmp(k, "threads")) { // threads TEAM NAME
		thread_info ti; int32 cookie = 0; int n = 0;
		while (get_next_thread_info(atoi(a[2]), &cookie, &ti) == B_OK) if (strstr(ti.name, a[3])) n++;
		printf("%s threads: %d\n", a[3], n); return 0;
	}
	if (!strcmp(k, "clock")) { Clock(c > 2 ? a[2] : "clock"); return 0; }
	if (!strcmp(k, "mark")) { remove("/tmp/tt.base"); Clock("mark"); return 0; }
	app = BMessenger(SIG);
	if (!app.IsValid()) { printf("Time is not running\n"); return 1; }
	BMessenger t; BMessage r;
	if (!strcmp(k, "get")) { Get(a[2], a[3]); return 0; }
	if (!strcmp(k, "win")) { // four characters to the window
		if (!Target(NULL, t)) return 1;
		uint32 w = ((uint8)a[2][0] << 24) | ((uint8)a[2][1] << 16) | ((uint8)a[2][2] << 8) | (uint8)a[2][3];
		BMessage m(w); t.SendMessage(&m); snooze(300000); return 0;
	}
	if (!strcmp(k, "view")) { // view VIEW four characters
		if (!Target(a[2], t)) return 1;
		uint32 w = ((uint8)a[3][0] << 24) | ((uint8)a[3][1] << 16) | ((uint8)a[3][2] << 8) | (uint8)a[3][3];
		BMessage m(w); t.SendMessage(&m); snooze(300000); return 0;
	}
	if (!strcmp(k, "server")) { // server TEXT : text of the server field
		BMessage m(B_SET_PROPERTY); m.AddSpecifier("Value"); m.AddSpecifier("View", (int32)0); m.AddSpecifier("View", "Network time"); m.AddSpecifier("Window", (int32)0);
		m.AddString("data", a[2]); Ask(m, r); int32 e = 0; r.FindInt32("error", &e); if (e) printf("server: error %x\n", (int)e); return 0;
	}
	if (!strcmp(k, "set")) { // set VIEW int : value only
		BMessage m(B_SET_PROPERTY); m.AddSpecifier("Value"); Spec(m, a[2]); m.AddInt32("data", atoi(a[3])); Ask(m, r); return 0;
	}
	if (!strcmp(k, "key")) { // key VIEW byte...
		if (!Target(a[2], t)) return 1;
		for (int i = 3; i < c; i++) {
			char b[2] = { (char)strtol(a[i], NULL, 0), 0 };
			BMessage m(B_KEY_DOWN); m.AddInt64("when", system_time()); m.AddInt32("key", 0); m.AddInt32("raw_char", b[0]);
			m.AddInt32("modifiers", 0); m.AddInt8("byte", b[0]); m.AddString("bytes", b);
			t.SendMessage(&m); snooze(60000);
		}
		return 0;
	}
	if (!strcmp(k, "mouse")) { // mouse VIEW d|m|u x y ...
		if (!Target(a[2], t)) return 1;
		for (int i = 3; i + 2 < c; i += 3) {
			BPoint p(atof(a[i + 1]), atof(a[i + 2]));
			BMessage m(a[i][0] == 'd' ? B_MOUSE_DOWN : a[i][0] == 'm' ? B_MOUSE_MOVED : B_MOUSE_UP);
			m.AddInt64("when", system_time()); m.AddPoint("be:view_where", p); m.AddPoint("screen_where", p); m.AddPoint("where", p);
			m.AddInt32("buttons", a[i][0] == 'u' ? 0 : 1); m.AddInt32("clicks", 1); m.AddInt32("modifiers", 0); m.AddInt32("be:transit", B_INSIDE_VIEW);
			t.SendMessage(&m); snooze(100000);
		}
		return 0;
	}
	printf("clock mark get win set key mouse\n"); return 1;
}
