// Drives the real Network window, its add-ons, and the running net_server.
#include <map>
#include <string>
#include <vector>
#include <Alert.h>
#include <Application.h>
#include <Button.h>
#include <OutlineListView.h>
#include <String.h>
#include <TextControl.h>
#include <TextView.h>
#include <Window.h>
#include <NetworkSettings.h>
#include <NetworkSettingsAddOn.h>
#include <ObjectList.h>
#define private public
#define protected public
#include "NetworkWindow.h"
#include "ServiceListItem.h"
#undef private
#undef protected
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <image.h>
#include <sys/time.h>
#include <unistd.h>
#include <netinet/in.h>
#include <sys/socket.h>

static const char* kFile = "/boot/system/settings/network/services";
static NetworkWindow* w;

static void sh(const char* c) { fflush(stdout); system(c); }
static void file() { BString c; c.SetToFormat("tr -s ' \\t\\n' ' ' < %s | sed 's/^/    file: /'; echo", kFile); sh(c.String()); }
static void put(const char* text) { FILE* f = fopen(kFile, "w"); fputs(text, f); fclose(f); snooze(3000000); }
static void openWindow() {
	if (w != NULL) { w->Lock(); w->Quit(); snooze(500000); }
	w = new NetworkWindow; w->Show(); snooze(1500000);
}
static BListItem* find(const char* label) {
	for (int32 i = 0; i < w->fListView->FullListCountItems(); i++) {
		BListItem* item = w->fListView->FullListItemAt(i);
		const char* n = NetworkWindow::_ItemName(item);
		if (n != NULL && strcmp(n, label) == 0) return item;
	}
	printf("NO ITEM %s\n", label); fflush(stdout); _exit(2); return NULL;
}
static void pick(const char* label) {
	w->Lock(); BListItem* i = find(label); w->fListView->Select(w->fListView->IndexOf(i)); w->_SelectItem(i); w->Unlock();
}
static BButton* toggler() { return dynamic_cast<BButton*>(w->FindView("toggler")); }
static void click() { w->Lock(); BButton* b = toggler(); if (b == NULL) puts("NO BUTTON"); else if (!b->IsEnabled()) puts("    (button is greyed out, click has no effect)"); else b->Invoke(); w->Unlock(); }
static void revert() { w->Lock(); if (!w->fRevertButton->IsEnabled()) puts("    (Revert is greyed out, click has no effect)"); else w->fRevertButton->Invoke(); w->Unlock(); }
static void state(const char* what, const char* label, const char* name) {
	w->Lock(); ServiceListItem* i = dynamic_cast<ServiceListItem*>(find(label));
	BButton* b = toggler(); BNetworkSettings s;
	printf("  %-38s list=%s button=%s%s Revert=%s net_server=%s\n", what, i->fEnabled ? "on" : "off",
		b ? b->Label() : "-", b && !b->IsEnabled() ? "(grey)" : "",
		w->fRevertButton->IsEnabled() ? "active" : "grey", s.Service(name).IsRunning() ? "on" : "off");
	w->Unlock(); fflush(stdout);
}
static BTextView* textOf(BView* v) {
	for (int32 i = 0; v != NULL && i < v->CountChildren(); i++) {
		BTextView* t = dynamic_cast<BTextView*>(v->ChildAt(i)); if (t) return t;
		t = textOf(v->ChildAt(i)); if (t) return t;
	}
	return NULL;
}
static void alerts() {
	int n = 0;
	for (int32 i = be_app->CountWindows() - 1; i >= 0; i--) {
		BAlert* a = dynamic_cast<BAlert*>(be_app->WindowAt(i));
		if (a != NULL && a->Lock()) { n++; printf("    alert: \"%s\"\n", a->TextView()->Text()); a->Quit(); }
	}
	if (n == 0) puts("    no alert");
	fflush(stdout);
}
static BTextControl* hostControl(BView* v) {
	for (int32 i = 0; i < v->CountChildren(); i++) {
		BTextControl* t = dynamic_cast<BTextControl*>(v->ChildAt(i)); if (t) return t;
		t = hostControl(v->ChildAt(i)); if (t) return t;
	}
	return NULL;
}
static BButton* applyButton(BView* v) {
	for (int32 i = 0; i < v->CountChildren(); i++) {
		BButton* t = dynamic_cast<BButton*>(v->ChildAt(i)); if (t) return t;
		t = applyButton(v->ChildAt(i)); if (t) return t;
	}
	return NULL;
}
static void host(const char* name) {
	w->Lock(); hostControl(w->fAddOnShellView)->SetText(name); applyButton(w->fAddOnShellView)->Invoke(); w->Unlock(); snooze(700000);
	char h[300] = ""; int r = gethostname(h, sizeof(h));
	w->Lock(); printf("  apply \"%.40s%s\" (%d): saved \"%.40s\" (%d) Revert=%s\n", name, strlen(name) > 40 ? "..." : "", (int)strlen(name), r == 0 ? h : "-", (int)strlen(h), w->fRevertButton->IsEnabled() ? "active" : "grey"); w->Unlock();
	alerts();
}

#define FTP "service ftp {\n\tlaunch\t/boot/system/bin/ftpd -l\n\tport\t2121\n}\n"
static std::string sOther;

static void both(const char* s) { std::string t(s); t += sOther; put(t.c_str()); }

static void tryPort(int port) {
	int s = socket(AF_INET, SOCK_STREAM, 0); struct sockaddr_in a; memset(&a, 0, sizeof(a));
	a.sin_family = AF_INET; a.sin_port = htons(port); a.sin_addr.s_addr = htonl(0x7f000001);
	if (connect(s, (struct sockaddr*)&a, sizeof(a)) != 0) { printf("    port %d: can not connect: %s\n", port, strerror(errno)); fflush(stdout); close(s); return; }
	struct timeval t = { 6, 0 }; setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, &t, sizeof(t));
	unsigned char b[60]; errno = 0; ssize_t n = recv(s, b, sizeof(b), 0);
	if (n <= 0) printf("    port %d: connected, but no answer (%d, %s)\n", port, (int)n, n == 0 ? "closed" : strerror(errno));
	else { printf("    port %d: %d bytes: ", port, (int)n); for (int i = 0; i < n; i++) if (b[i] >= 32 && b[i] < 127) putchar(b[i]); else if (b[i] != 13 && b[i] != 10) printf("<%d>", b[i]); puts(""); }
	fflush(stdout); close(s);
}

static int32 run(void* a) {
	bool ssh = a != NULL;
	{ FILE* f = fopen(kFile, "r"); char b[4000]; size_t n = f ? fread(b, 1, sizeof(b) - 1, f) : 0; b[n] = 0; if (f) fclose(f); sOther = b; }
	if (a == (void*)2) {
		image_info ii; int32 ck = 0; int stale = 0;
		both(FTP); openWindow();
		while (get_next_image_info(0, &ck, &ii) == B_OK) if (strstr(ii.name, "Network Settings") && !strstr(ii.name, "/system/")) printf("  loaded: %s\n", ii.name);
		pick("FTP server"); snooze(500000);
		for (int i = 0; i < 40; i++) {
			if (i == 20) { printf("  idle: %d of 20 stale after 1.5 s\n", stale); stale = 0; sh("for i in 1 2 3 4 5 6; do (timeout 60 sh -c 'while :; do :; done' > /dev/null 2>&1 &); done"); }
			click(); snooze(1500000);
			w->Lock(); ServiceListItem* it = dynamic_cast<ServiceListItem*>(find("FTP server")); BNetworkSettings s;
			if (it->fEnabled != s.Service("ftp").IsRunning()) stale++;
			w->Unlock();
		}
		printf("  under load: %d of 20 stale after 1.5 s\nEND\n", stale); fflush(stdout); put(sOther.c_str()); _exit(0);
	}
	if (ssh) {
		if (a != (void*)3) {
		puts("S. SSH, custom port argument");
		put("service ssh {\n\tlaunch\t/boot/system/bin/sshd -D -p 2222\n\tstand_alone\n}\n"); openWindow(); pick("SSH server"); snooze(500000);
		state("opened", "SSH server", "ssh"); click(); snooze(3000000); state("clicked", "SSH server", "ssh"); file();
		click(); snooze(3000000); state("clicked again", "SSH server", "ssh"); file();
		tryPort(2222);
		}
		puts("S2. no entry, no sshd user"); sh("userdel sshd; grep -c '^sshd' /etc/passwd"); put("# none\n"); openWindow(); pick("SSH server"); snooze(500000);
		state("opened", "SSH server", "ssh"); click(); snooze(3000000); state("clicked", "SSH server", "ssh"); file(); alerts(); sh("grep '^sshd' /etc/passwd");
		puts("END"); fflush(stdout); put(sOther.c_str()); _exit(0);
	}
	puts("A. FTP with its own port and arguments: turn it off and on again");
	both(FTP); openWindow(); pick("FTP server"); snooze(500000); state("opened", "FTP server", "ftp"); file();
	click(); snooze(100000); state("clicked, 0.1 s later", "FTP server", "ftp"); snooze(3000000); state("3 s later", "FTP server", "ftp"); file();
	click(); snooze(3000000); state("clicked again, 3 s later", "FTP server", "ftp"); file();

	puts("B. turn it off, then Revert");
	both(FTP); openWindow(); pick("FTP server"); snooze(500000); click(); snooze(3000000); state("clicked", "FTP server", "ftp");
	revert(); snooze(3000000); state("Revert", "FTP server", "ftp"); file();

	puts("C. another panel right after the click, then back");
	both(FTP); openWindow(); pick("FTP server"); snooze(500000); click(); snooze(100000); pick("Telnet server"); snooze(2000000); pick("FTP server"); snooze(500000);
	state("back on FTP", "FTP server", "ftp"); click(); snooze(2000000); state("clicked", "FTP server", "ftp");

	puts("D. Revert while another panel is shown");
	both(FTP); openWindow(); pick("FTP server"); snooze(500000); click(); snooze(2000000); pick("Telnet server"); snooze(500000); revert(); snooze(2000000);
	pick("FTP server"); snooze(500000); state("back on FTP", "FTP server", "ftp"); file();

	puts("E. no entry; a disabled one; one without launch");
	both(""); openWindow(); pick("FTP server"); snooze(500000); state("none, opened", "FTP server", "ftp"); click(); snooze(3000000); state("clicked", "FTP server", "ftp"); file(); revert(); snooze(3000000); state("Revert", "FTP server", "ftp"); file();
	both("service ftp {\n\tdisabled\n\tlaunch\t/boot/system/bin/ftpd\n\tport\t2121\n}\n"); openWindow(); pick("FTP server"); snooze(500000); state("disabled, opened", "FTP server", "ftp"); click(); snooze(3000000); state("clicked", "FTP server", "ftp"); file();
	both("service ftp {\n\tport\t2121\n}\n"); openWindow(); pick("FTP server"); snooze(500000); state("no launch, opened", "FTP server", "ftp"); click(); snooze(3000000); state("clicked", "FTP server", "ftp"); file();

	puts("F. the file is changed by something else");
	both(FTP); openWindow(); pick("FTP server"); snooze(500000); state("opened", "FTP server", "ftp"); both(""); state("entry removed, 3 s later", "FTP server", "ftp"); both(FTP); state("entry added, 3 s later", "FTP server", "ftp");

	puts("G. the file can't be written");
	both(FTP); openWindow(); pick("FTP server"); snooze(500000); { BString c; c.SetToFormat("rm %s; mkdir %s", kFile, kFile); sh(c.String()); } snooze(2000000);
	click(); snooze(2000000); state("clicked", "FTP server", "ftp"); alerts(); { BString c; c.SetToFormat("rmdir %s", kFile); sh(c.String()); }

	puts("H. the port is taken");
	both(""); int ps = socket(AF_INET, SOCK_STREAM, 0); struct sockaddr_in pa; memset(&pa, 0, sizeof(pa)); pa.sin_family = AF_INET; pa.sin_port = htons(21); printf("  bind to port 21: %d\n", bind(ps, (struct sockaddr*)&pa, sizeof(pa))); listen(ps, 1); openWindow(); pick("FTP server"); snooze(500000); click(); snooze(3000000); state("clicked", "FTP server", "ftp"); click(); snooze(2000000); state("clicked again", "FTP server", "ftp"); close(ps);

	puts("I. hostname");
	put(sOther.c_str()); sethostname("shredder", 8); openWindow(); pick("Hostname settings"); snooze(500000);
	std::string l63(63, 'a'), l64(64, 'a'), n253 = l63 + "." + l63 + "." + l63 + "." + std::string(61, 'b'), n254 = n253 + "b", n300(300, 'c');
	host("my host"); host("host_name"); host("-host"); host("host-"); host("a..b"); host("host."); host("h\xc3\xb6st"); host("");
	host(l64.c_str()); host(n254.c_str()); host(n300.c_str());
	host("My-PC2"); host("  padded.example.org "); host(l63.c_str()); host(n253.c_str()); host("a");
	revert(); snooze(1000000); { char h[300] = ""; gethostname(h, 300); w->Lock(); printf("  Revert: saved \"%s\" field \"%s\" Revert=%s\n", h, hostControl(w->fAddOnShellView)->Text(), w->fRevertButton->IsEnabled() ? "active" : "grey"); w->Unlock(); }
	sh("mv /boot/system/settings/network/hostname /tmp/hn; mkdir /boot/system/settings/network/hostname"); w->Lock(); hostControl(w->fAddOnShellView)->SetText("other"); applyButton(w->fAddOnShellView)->Invoke(); w->Unlock(); snooze(700000); puts("  apply when the file can't be written"); alerts();
	sh("rmdir /boot/system/settings/network/hostname; mv /tmp/hn /boot/system/settings/network/hostname");
	puts("END"); fflush(stdout); _exit(0); return 0;
}

int main(int argc, char** argv) {
	if (argc > 2) { tryPort(atoi(argv[2])); return 0; }
	BApplication app("application/x-vnd.svctest");
	resume_thread(spawn_thread(run, "t", B_NORMAL_PRIORITY, argc > 1 ? (void*)(strcmp(argv[1], "race") == 0 ? 2 : strcmp(argv[1], "nouser") == 0 ? 3 : 1) : NULL));
	app.Run(); return 0;
}
