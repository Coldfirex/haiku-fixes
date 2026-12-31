// Drives the real Network window with the IPv4 and IPv6 add-ons and the
// running net_server.
#include <map>
#include <string>
#include <vector>
#include <Alert.h>
#include <Application.h>
#include <Button.h>
#include <MenuItem.h>
#include <OutlineListView.h>
#include <PopUpMenu.h>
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
#include "InterfaceAddressView.h"
#include "IPAddressControl.h"
#undef private
#undef protected
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#define IF "/dev/net/ipro1000/0"
static const char* kFile = "/boot/system/settings/network/interfaces";
static NetworkWindow* w;
static const char* sIF = IF;

static void sh(const char* c) { fflush(stdout); system(c); }
static void file() { BString c; c.SetToFormat("tr -s ' \\t\\n' ' ' < %s | sed 's/^/    file: /'; echo", kFile); sh(c.String()); }
static void live() { BString c; c.SetToFormat("ifconfig %s | grep 'inet' | grep -v 'fe80' | sed 's/^[ \\t]*/    live: /'", sIF); sh(c.String()); }
static void put(const char* text, int wait = 9) { FILE* f = fopen(kFile, "w"); fputs(text, f); fclose(f); snooze(wait * 1000000LL); }
static void openWindow() {
	if (w != NULL) { w->Lock(); w->Quit(); snooze(500000); }
	w = new NetworkWindow; w->Show(); snooze(1500000);
}
static BListItem* find(const char* label) {
	NetworkWindow::ItemMap::iterator f = w->fInterfaceItemMap.find(BString(sIF));
	if (f != w->fInterfaceItemMap.end()) {
		for (int32 i = 0; i < w->fListView->CountItemsUnder(f->second, true); i++) {
			BListItem* item = w->fListView->ItemUnderAt(f->second, true, i);
			const char* n = NetworkWindow::_ItemName(item);
			if (n != NULL && strstr(n, label) != NULL) return item;
		}
	}
	printf("NO ITEM %s\n", label); fflush(stdout); _exit(2); return NULL;
}
static InterfaceAddressView* viewIn(BView* v) {
	for (int32 i = 0; v != NULL && i < v->CountChildren(); i++) {
		InterfaceAddressView* t = dynamic_cast<InterfaceAddressView*>(v->ChildAt(i)); if (t) return t;
		t = viewIn(v->ChildAt(i)); if (t) return t;
	}
	return NULL;
}
static InterfaceAddressView* pick(const char* label) {
	w->Lock(); BListItem* i = find(label); w->fListView->Select(w->fListView->IndexOf(i)); w->_SelectItem(i);
	InterfaceAddressView* v = viewIn(w->fAddOnShellView); w->Unlock();
	if (v == NULL) { printf("NO VIEW %s\n", label); fflush(stdout); _exit(3); }
	return v;
}
static const char* mode(uint32 m) { return m == 'iato' ? "auto" : m == 'istc' ? "static" : m == 'ioff' ? "disabled" : "?"; }
static void show(const char* what, const char* label) {
	InterfaceAddressView* v = pick(label); w->Lock();
	printf("  %-34s %s shows %s \"%s\" gateway \"%s\", Revert %s\n", what, label, mode(v->_Mode()), v->fAddressField->Text(), v->fGatewayField->Text(),
		w->fRevertButton->IsEnabled() ? "active" : "grey");
	w->Unlock(); fflush(stdout);
}
static void setMode(const char* label, uint32 m) {
	InterfaceAddressView* v = pick(label); w->Lock(); BMenuItem* i = v->fModePopUpMenu->FindItem(m); i->SetMarked(true);
	BMessage msg(m); w->PostMessage(&msg, v); w->Unlock(); snooze(500000);
}
static void setStatic(const char* a) {
	setMode("IPv4", 'istc'); InterfaceAddressView* v = pick("IPv4"); w->Lock();
	v->fAddressField->SetText(a); v->fNetmaskField->SetText("255.255.255.0"); v->fGatewayField->SetText("10.77.0.2");
	v->fApplyButton->Invoke(); w->Unlock(); snooze(6000000);
}
static void alerts() {
	for (int32 i = be_app->CountWindows() - 1; i >= 0; i--) {
		BAlert* a = dynamic_cast<BAlert*>(be_app->WindowAt(i));
		if (a != NULL && a->Lock()) { printf("    alert: \"%s\"\n", a->TextView()->Text()); a->Quit(); }
	}
	fflush(stdout);
}
static void revert() {
	w->Lock(); bool on = w->fRevertButton->IsEnabled(); if (on) w->fRevertButton->Invoke(); w->Unlock();
	puts(on ? "  -- Revert clicked" : "  -- Revert is grey, nothing happens"); fflush(stdout); snooze(10000000); alerts();
}

#define A4 "\taddress inet {\n\t\tauto_config\ttrue\n\t}\n"
#define A6 "\taddress inet6 {\n\t\tauto_config\ttrue\n\t}\n"
#define S4 "\taddress inet {\n\t\taddress\t10.77.0.40\n\t\tmask\t255.255.255.0\n\t\tgateway\t10.77.0.2\n\t}\n"
#define HEAD "interface " IF " {\n"

static int32 run(void*) {
	puts("A. nothing saved, IPv4 set to a static address, Revert");
	put("# none\n"); sh("ifconfig " IF " auto-config; sleep 6"); openWindow(); show("opened", "IPv4"); live();
	{ BString c; c.SetToFormat("listimage %d | grep -o '/[^ ]*Settings/IPv.Interface\\|/[^ ]*IPv.Interface' | sed 's/^/  loaded: /'", (int)getpid()); sh(c.String()); }
	setStatic("10.77.0.50"); show("applied", "IPv4"); file(); live();
	revert(); show("reverted", "IPv4"); file(); live();

	puts("B. IPv4 changed, then IPv6 opened and disabled, Revert");
	put(HEAD A4 A6 "}\n"); openWindow(); show("opened", "IPv4");
	setStatic("10.77.0.51"); setMode("IPv6", 'ioff'); snooze(5000000); show("changed", "IPv4"); show("changed", "IPv6"); file();
	revert(); show("reverted", "IPv4"); show("reverted", "IPv6"); file(); live();

	puts("C. IPv6 disabled, then IPv4 opened and changed, Revert");
	put(HEAD A4 A6 "}\n"); openWindow(); setMode("IPv6", 'ioff'); snooze(5000000); setStatic("10.77.0.52"); file();
	revert(); show("reverted", "IPv4"); show("reverted", "IPv6"); file(); live();

	puts("D. static address set to automatic, Revert");
	put(HEAD S4 A6 "}\n"); openWindow(); show("opened", "IPv4"); setMode("IPv4", 'iato'); snooze(9000000); show("changed", "IPv4"); file();
	revert(); show("reverted", "IPv4"); file(); live(); revert();

	puts("E. the MTU is changed in the file while the window is open, then IPv4, Revert");
	put(HEAD A4 A6 "}\n"); openWindow(); show("opened", "IPv4"); put(HEAD A4 A6 "\tmtu\t1400\n}\n"); show("mtu saved by someone else", "IPv4");
	setStatic("10.77.0.54"); file(); revert(); show("reverted", "IPv4"); file();

	puts("F. only IPv4 saved, Revert after both changed");
	put(HEAD S4 "}\n"); openWindow(); show("opened", "IPv4"); setMode("IPv6", 'ioff'); snooze(4000000); setStatic("10.77.0.55"); file();
	revert(); show("reverted", "IPv4"); show("reverted", "IPv6"); file(); live();
	puts("G. tunnel with only IPv6 saved, IPv4 set to a static address, Revert");
	sIF = "tun/0"; put("interface tun/0 {\n" A6 "}\n"); sh("ifconfig tun/0 | head -4 | sed 's/^/    /'"); openWindow(); show("opened", "IPv4"); live();
	setStatic("10.99.0.50"); show("applied", "IPv4"); file(); live();
	revert(); show("reverted", "IPv4"); file(); live(); sh("ifconfig tun/0 | grep -i 'configuring\\|UP' | sed 's/^/    /'");
	puts("H. tunnel with nothing saved, IPv4 set to a static address, Revert");
	sh("ifconfig --delete tun/0"); put("# none\n"); sh("ifconfig tun/0 up"); snooze(3000000); openWindow(); show("opened", "IPv4"); live();
	setStatic("10.99.0.51"); show("applied", "IPv4"); file(); revert(); show("reverted", "IPv4"); file(); live(); sh("ifconfig --delete tun/0");
	puts("I. tunnel with nothing saved and an IPv4 address from ifconfig, only IPv6 disabled, Revert");
	put("# none\n"); sh("ifconfig tun/0 10.99.0.60 255.255.255.0 up"); snooze(3000000); openWindow(); live();
	setMode("IPv6", 'ioff'); snooze(9000000); file(); live(); revert(); show("reverted", "IPv6"); show("reverted", "IPv4"); file(); live(); sh("ifconfig --delete tun/0");
	puts("TEST END"); fflush(stdout); _exit(0); return 0;
}

int main() {
	BApplication app("application/x-vnd.revtest");
	resume_thread(spawn_thread(run, "t", B_NORMAL_PRIORITY, NULL));
	app.Run(); return 0;
}
