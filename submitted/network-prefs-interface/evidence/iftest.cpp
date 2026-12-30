// Drives the real InterfaceAddressView with the running net_server.
#define private public
#define protected public
#include "InterfaceAddressView.h"
#include "IPAddressControl.h"
#undef private
#undef protected
#include <Application.h>
#include <Button.h>
#include <ControlLook.h>
#include <MenuItem.h>
#include <NetworkInterface.h>
#include <NetworkRoster.h>
#include <PopUpMenu.h>
#include <TextView.h>
#include <Window.h>
#include <net_notifications.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static const char* IF = "/dev/net/ipro1000/0";
static const char* kFile = "/boot/system/settings/network/interfaces";
static int sEvents = 0;

class W : public BWindow {
public:
	W() : BWindow(BRect(100, 100, 600, 400), "iftest", B_TITLED_WINDOW, 0),
		view(NULL) {}
	virtual void MessageReceived(BMessage* m) {
		if (m->what == B_NETWORK_MONITOR) {
			const char* i = m->GetString("interface", NULL);
			if (i != NULL && strcmp(i, IF) == 0) sEvents++;
			if (view != NULL) view->ConfigurationUpdated(*m);
		} else BWindow::MessageReceived(m);
	}
	InterfaceAddressView* view;
};

static W* w;
static BNetworkSettings* settings;

static const char* mode(uint32 m) {
	return m == 'iato' ? "auto" : m == 'istc' ? "static" : m == 'ioff' ? "disabled" : "?";
}
static void show(const char* what) {
	w->Lock(); InterfaceAddressView* v = w->view;
	BView* f = w->CurrentFocus();
	const char* fn = f == v->fAddressField->TextView() ? "address"
		: f == v->fNetmaskField->TextView() ? "netmask"
		: f == v->fGatewayField->TextView() ? "gateway" : "none";
	printf("  %-34s mode=%s address=\"%s\" mask=\"%s\" gateway=\"%s\" focus=%s\n", what,
		mode(v->_Mode()), v->fAddressField->Text(), v->fNetmaskField->Text(),
		v->fGatewayField->Text(), fn);
	w->Unlock(); fflush(stdout);
}
static void open(int family) {
	w->Lock();
	if (w->view != NULL) { w->view->RemoveSelf(); delete w->view; w->view = NULL; }
	delete settings; settings = new BNetworkSettings;
	w->view = new InterfaceAddressView(family, IF, *settings);
	w->AddChild(w->view); w->view->ResizeTo(500, 300);
	w->Unlock(); snooze(300000);
}
static void pick(uint32 m) {
	w->Lock(); BMessage msg(m); 
	w->view->fModePopUpMenu->FindItem(m)->SetMarked(true);
	w->PostMessage(&msg, w->view); w->Unlock(); snooze(500000);
}
static void type(const char* a, const char* m, const char* g) {
	w->Lock();
	if (a) w->view->fAddressField->SetText(a);
	if (m) w->view->fNetmaskField->SetText(m);
	if (g) w->view->fGatewayField->SetText(g);
	w->Unlock(); snooze(300000);
}
static void apply() { w->PostMessage('aply', w->view); snooze(1000000); }
static void sh(const char* c) { fflush(stdout); system(c); }
static void file() { BString c; c.SetToFormat("tr -s ' \\t\\n' ' ' < %s | sed 's/^/  file: /'; echo", kFile); sh(c); }
static void put(const char* text, int wait = 8) {
	FILE* f = fopen(kFile, "w"); fputs(text, f); fclose(f); snooze(wait * 1000000);
}
static void closeAlerts() {
	int n = 0;
	for (int i = be_app->CountWindows() - 1; i >= 0; i--) {
		BWindow* x = be_app->WindowAt(i);
		if (x != w && x->Lock()) {
			if (!x->IsHidden() && strcmp(x->Title(), "iftest") != 0
				&& x->Feel() != B_NORMAL_WINDOW_FEEL) { n++; x->Quit(); }
			else x->Unlock();
		}
	}
	printf("  alerts closed: %d\n", n);
}
static void bounce() {
	int e = sEvents; BString c;
	c.SetToFormat("ifconfig %s down; sleep 2; ifconfig %s up; sleep 3", IF, IF);
	sh(c); printf("  (real events seen: %d)\n", sEvents - e);
}

#define AUTO "interface /dev/net/ipro1000/0 {\n\taddress inet {\n\t\tauto_config\ttrue\n\t}\n\taddress inet6 {\n\t\tauto_config\ttrue\n\t}\n"
#define STATIC "interface /dev/net/ipro1000/0 {\n\taddress inet {\n\t\taddress\t10.77.0.40\n\t\tmask\t255.255.255.0\n\t\tgateway\t10.77.0.2\n\t}\n\taddress inet6 {\n\t\tauto_config\ttrue\n\t}\n}\n"

static int32 run(void*) {
	puts("A. apply an address: other settings of the interface");
	put(AUTO "\tdisabled\ttrue\n\tmtu\t1400\n\tnetwork TestNet {\n\t\tmac\t00:11:22:33:44:55\n\t}\n}\n");
	open(AF_INET); file(); pick('istc'); type("10.77.0.50", "255.255.255.0", "10.77.0.2"); apply(); file();
	snooze(4000000); sh("ifconfig /dev/net/ipro1000/0 | grep -E 'inet addr|flags|UP|MTU' | sed 's/^/  /'");

	puts("A2. the same, after the interface has been enabled");
	put(AUTO "\tdisabled\ttrue\n\tnetwork TestNet {\n\t\tmac\t00:11:22:33:44:55\n\t}\n}\n");
	open(AF_INET); sh("ifconfig /dev/net/ipro1000/0 up; sleep 6"); open(AF_INET); pick('istc'); type("10.77.0.53", "255.255.255.0", "10.77.0.2"); apply(); file();
	snooze(6000000); sh("ifconfig /dev/net/ipro1000/0 | grep -E 'inet addr|MTU' | sed 's/^/  /'");

	puts("B. events while typing");
	put(STATIC); open(AF_INET); show("opened");
	w->Lock(); w->view->fGatewayField->MakeFocus(true); w->Unlock();
	show("focus put in gateway"); bounce(); show("events, nothing typed");
	w->Lock(); w->view->fGatewayField->MakeFocus(true); w->Unlock();
	type("10.77.0.6", NULL, NULL); show("typed part of an address"); bounce(); show("events after typing");
	put(AUTO "}\n"); open(AF_INET); show("opened, auto");
	pick('istc'); show("Static chosen"); type("10.77.0.60", NULL, NULL); bounce(); show("events after typing");
	apply(); show("applied"); snooze(6000000); show("6 s after applying"); file();
	type("10.77.0.7", NULL, NULL); w->Lock(); w->view->Revert(); w->Unlock(); snooze(8000000); show("typed, then Revert"); file();

	puts("C. IPv6 disabled, opened again");
	put(AUTO "}\n"); open(AF_INET6); show("opened"); pick('ioff'); show("Disabled chosen"); snooze(8000000);
	sh("ifconfig /dev/net/ipro1000/0 | grep inet6 | sed 's/^/  /'"); show("8 s later"); open(AF_INET6); show("opened again");
	bounce(); show("after events"); file();
	pick('istc'); type("fd00::51", "ffff:ffff:ffff:ffff::", ""); apply(); snooze(6000000); show("static fd00::51 applied");
	open(AF_INET6); show("opened again"); sh("ifconfig /dev/net/ipro1000/0 | grep inet6 | sed 's/^/  /'"); file();

	puts("D. addresses");
	const char* a4[] = { "10.77.0.51:80", "0.0.0.0:80", "0.0.0.0", "1.1", "0x0a.77.0.51", "10.77.0.051", " 10.77.0.51 ", "10.77.0.52", NULL };
	for (int i = 0; a4[i]; i++) { put(AUTO "}\n", 3); open(AF_INET); pick('istc'); type(a4[i], "255.255.255.0", ""); apply(); printf(" >%s<\n", a4[i]); file(); closeAlerts(); }
	const char* a6[] = { "[fd00::51]:80", "fd00::52", NULL };
	for (int i = 0; a6[i]; i++) { put(AUTO "}\n", 3); open(AF_INET6); pick('istc'); type(a6[i], "ffff:ffff:ffff:ffff::", ""); apply(); printf(" >%s<\n", a6[i]); file(); closeAlerts(); }
	puts("E. what the control accepts as a DNS server");
	const char* d[] = { "1.1.1.1", "1.1.1.1.", "1.1", "8.8.8.8:53", "8.8.8.8%x", "fd00::1", "fe80::1%zone", "fe80::1%", "[fd00::1]:53", NULL };
	w->Lock(); IPAddressControl* c = new IPAddressControl(AF_UNSPEC, "", "d"); w->AddChild(c); w->Unlock();
	for (int i = 0; d[i]; i++) { w->Lock(); c->SetText(d[i]); c->_UpdateMark(); printf("  %-14s %s\n", d[i], (c->fLook & BControlLook::B_INVALID) != 0 ? "invalid" : "valid"); w->Unlock(); }
	puts("END"); fflush(stdout); _exit(0); return 0;
}

int main() {
	BApplication app("application/x-vnd.iftest");
	w = new W; w->Show();
	BNetworkRoster::Default().StartWatching(w, B_WATCH_NETWORK_INTERFACE_CHANGES | B_WATCH_NETWORK_LINK_CHANGES);
	resume_thread(spawn_thread(run, "t", B_NORMAL_PRIORITY, NULL));
	app.Run(); return 0;
}
