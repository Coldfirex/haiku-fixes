// Stands in for the wpa_supplicant and writes down the join requests.
#include <Application.h>
#include <NetworkAddress.h>
#include <stdio.h>
class App : public BApplication {
public:
	App() : BApplication("application/x-vnd.malinen-wpa_supplicant") {}
	void MessageReceived(BMessage* m)
	{
		if (m->what != 'WPAj') { BApplication::MessageReceived(m); return; }
		BNetworkAddress a; m->FindFlat("address", &a);
		uint32 mode = 0; bool hasMode = m->FindUInt32("authentication", &mode) == B_OK;
		const char* p = NULL; m->FindString("password", &p);
		printf("JOIN \"%s\" %s mode %s%d password %s%s%s\n", m->GetString("name", "-"),
			a.Family() == AF_LINK ? a.ToString().String() : "no-address", hasMode ? "" : "missing:",
			(int)mode, p != NULL ? p : "none", m->GetBool("automatic", false) ? " automatic" : " at-start",
			!hasMode ? " -> ASKS THE USER" : mode > 0 && p == NULL ? " -> asks unless in the keystore" : "");
		fflush(stdout);
	}
};
int main() { App().Run(); return 0; }
