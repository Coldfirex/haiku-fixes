// network and page fault rates when the counter goes down, per refresh interval
#include <stdio.h>
#include <string.h>
#include <Application.h>
#include "DataSource.h"
#include "SystemInfo.h"
int main()
{
	BApplication app("application/x-vnd.test-amrate");
	static const int ms[] = {100, 250, 500, 1000, 2000, 4000, 5000, 10000};
	SystemInfo info;
	printf("CPUs %d, CPU speed label: ", (int)info.CPUCount());
	CPUFrequencyDataSource f;
	printf("\"%s\"\n", f.Label());
	for (int i = 0; i < 8; i++) {
		NetworkUsageDataSource net(true); PageFaultsDataSource pf; BString t, p;
		info.fRetrievedNetwork = true; info.fBytesReceived = 50000000; info.fTime = 100000000;
		info.fSystemInfo.page_faults = 4294967000u;
		net.NextValue(info); pf.NextValue(info);
		info.fTime += ms[i] * 1000LL; info.fBytesReceived = 20000000; info.fSystemInfo.page_faults = 1000;
		int64 a = net.NextValue(info), b = pf.NextValue(info);
		net.Print(t, a); pf.Print(p, b);
		printf("%5d ms: network %lld \"%s\"; page faults %lld \"%s\"\n", ms[i], (long long)a, t.String(), (long long)b, p.String());
	}
	fflush(stdout); _exit(0);
}
