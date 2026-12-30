// dnstest.cpp: works the controls of the DNS settings view, one step per argument
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <netdb.h>
#include <Alert.h>
#include <Application.h>
#include <Button.h>
#include <GroupLayout.h>
#include <ListView.h>
#include <MenuField.h>
#include <MenuItem.h>
#include <Messenger.h>
#include <NetworkSettings.h>
#include <NetworkSettingsAddOn.h>
#include <TextControl.h>
#include <TextView.h>
#include <Window.h>
using namespace BNetworkKit;

BMessenger gNetworkWindow;
	// defined by the Network application otherwise

static BView*
find_view(BView* view, const char* label)
{
	for (BView* child = view->ChildAt(0); child != NULL;
			child = child->NextSibling()) {
		if (strcmp(label, "LIST") == 0) {
			if (dynamic_cast<BListView*>(child) != NULL)
				return child;
		} else {
			BControl* control = dynamic_cast<BControl*>(child);
			if (control != NULL && control->Label() != NULL
				&& strcmp(control->Label(), label) == 0)
				return child;
			BMenuField* field = dynamic_cast<BMenuField*>(child);
			if (field != NULL && strcmp(field->Label(), label) == 0)
				return child;
		}
		BView* found = find_view(child, label);
		if (found != NULL)
			return found;
	}
	return NULL;
}

static bool
enabled(BView* view, const char* label)
{
	BControl* control = dynamic_cast<BControl*>(find_view(view, label));
	return control != NULL && control->IsEnabled();
}

int
main(int argc, char** argv)
{
	BApplication app("application/x-vnd.test-dnstest");
	BNetworkSettings settings;
	BNetworkSettingsAddOn* addOn
		= instantiate_network_settings_add_on(-1, settings);
	uint32 cookie = 0;
	BNetworkSettingsItem* item = addOn->CreateNextItem(cookie);
	if (item == NULL) {
		printf("no item\n");
		return 1;
	}
	printf("  before view: revertable %d\n", item->IsRevertable());
	BView* view = item->View();
	BWindow* window = new BWindow(BRect(100, 100, 600, 500), "dnstest",
		B_TITLED_WINDOW, B_AUTO_UPDATE_SIZE_LIMITS);
	window->SetLayout(new BGroupLayout(B_VERTICAL));
	window->AddChild(view);
	window->Show();
	snooze(200000);

	for (int i = 1; i < argc; i++) {
		const char* arg = argv[i];
		const char* value = strchr(arg, '=');
		value = value == NULL ? "" : value + 1;
		BString name(arg);
		if (*value != '\0' || strchr(arg, '=') != NULL)
			name.Truncate(strchr(arg, '=') - arg);

		if (name == "lookup") {
			bigtime_t start = system_time();
			hostent* host = gethostbyname(value);
			printf("  lookup %s: %s after %.1f s\n", value,
				host != NULL ? "found" : hstrerror(h_errno),
				(system_time() - start) / 1000000.0);
			continue;
		}
		if (name == "wait") {
			snooze(atoi(value) * 1000000LL);
			continue;
		}

		bigtime_t start = system_time();
		window->Lock();
		BListView* list = dynamic_cast<BListView*>(find_view(view, "LIST"));
		BButton* button = NULL;
		if (name == "add") {
			dynamic_cast<BTextControl*>(find_view(view, "Server:"))
				->SetText(value);
			button = dynamic_cast<BButton*>(find_view(view, "Add"));
		} else if (name == "sel")
			list->Select(atoi(value));
		else if (name == "domain") {
			dynamic_cast<BTextControl*>(find_view(view, "Domain:"))
				->SetText(value);
		} else if (name == "mode") {
			BMenuField* field = dynamic_cast<BMenuField*>(
				find_view(view, "Mode:"));
			if (field == NULL)
				printf("  no mode in this build\n");
			else {
				BMenuItem* mode = field->Menu()->ItemAt(atoi(value));
				mode->SetMarked(true);
				mode->Messenger().SendMessage(mode->Message());
			}
		} else if (name == "revert")
			printf("  revert: %s\n", strerror(item->Revert()));
		else if (name != "show")
			button = dynamic_cast<BButton*>(find_view(view, name.String()));
		if (button != NULL) {
			if (button->IsEnabled())
				button->Invoke();
			else
				printf("  %s: button disabled\n", arg);
		}
		window->Unlock();

		// wait until the window has handled it
		snooze(100000);
		window->Lock();
		bigtime_t time = system_time() - start;
		if (time > 500000)
			printf("  %s: window busy for %.1f s\n", arg, time / 1000000.0);
		if (name == "show") {
			printf("  list:");
			for (int32 j = 0; j < list->CountItems(); j++) {
				printf(" [%s]",
					static_cast<BStringItem*>(list->ItemAt(j))->Text());
			}
			BMenuField* field = dynamic_cast<BMenuField*>(
				find_view(view, "Mode:"));
			printf("\n  domain [%s] mode %s selected %d revertable %d buttons "
				"up %d down %d remove %d add %d\n",
				dynamic_cast<BTextControl*>(find_view(view, "Domain:"))
					->Text(),
				field == NULL ? "-" : field->Menu()->FindMarked()->Label(),
				(int)list->CurrentSelection(), item->IsRevertable(),
				enabled(view, "Move up"), enabled(view, "Move down"),
				enabled(view, "Remove"), enabled(view, "Add"));
		}
		window->Unlock();

		snooze(100000);
		for (int32 j = app.CountWindows() - 1; j >= 0; j--) {
			BAlert* alert = dynamic_cast<BAlert*>(app.WindowAt(j));
			if (alert != NULL && alert->Lock()) {
				printf("  ALERT: %s\n", alert->TextView()->Text());
				alert->Quit();
			}
		}
	}

	window->Lock();
	view->RemoveSelf();
	window->Quit();
	delete item;
	delete addOn;
	printf("  done\n");
	return 0;
}
