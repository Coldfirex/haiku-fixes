/* libnetapi audit: services "disabled" flag. */
#include <stdio.h>
#include <Message.h>
#include <NetworkSettings.h>
using namespace BNetworkKit;
int
main()
{
	BMessage service;
	service.AddString("name", "telnet");
	service.AddString("launch", "/bin/login");
	service.AddBool("disabled", true);
	BNetworkServiceSettings settings(service);
	printf("service with disabled=true: InitCheck %s, IsEnabled() %s\n",
		settings.InitCheck() == B_OK ? "B_OK" : "error",
		settings.IsEnabled() ? "true (wrong)" : "false (right)");
	BMessage back;
	settings.GetMessage(back);
	printf("GetMessage writes disabled: %s\n",
		back.HasBool("disabled") ? "yes" : "no");
	return 0;
}
