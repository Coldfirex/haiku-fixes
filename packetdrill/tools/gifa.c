/* List what getifaddrs() returns, or why it fails. */
#include <errno.h>
#include <ifaddrs.h>
#include <stdio.h>
#include <string.h>
#include <sys/socket.h>
int main(void)
{
	struct ifaddrs *list, *a;
	int n = 0;
	if (getifaddrs(&list) != 0) {
		printf("getifaddrs: %s (%d)\n", strerror(errno), errno);
		return 1;
	}
	for (a = list; a != NULL; a = a->ifa_next) {
		printf("%s family %d\n", a->ifa_name,
			a->ifa_addr ? a->ifa_addr->sa_family : -1);
		n++;
	}
	freeifaddrs(list);
	printf("%d entries\n", n);
	return 0;
}
