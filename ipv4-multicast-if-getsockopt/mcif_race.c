/*
 * mcif_race LOCAL SECONDS READERS: one thread sets IP_MULTICAST_IF on a UDP
 * socket to LOCAL and back to INADDR_ANY (setsockopt frees the previous
 * address each time), while READERS threads read it with getsockopt(). Every
 * value read must be LOCAL or INADDR_ANY; anything else is memory that was
 * already freed (the kernel fills freed memory with 0xdeadbeef).
 */
#include <arpa/inet.h>
#include <netinet/in.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <time.h>
#include <unistd.h>

static int sSocket;
static struct in_addr sLocal;
static volatile int sStop;
static long sSets, sReads, sBad, sErrors;
static unsigned sFirstBad;


static void*
setter(void* cookie)
{
	struct in_addr any;
	any.s_addr = htonl(INADDR_ANY);
	while (!sStop) {
		if (setsockopt(sSocket, IPPROTO_IP, IP_MULTICAST_IF, &sLocal,
				sizeof(sLocal)) != 0
			|| setsockopt(sSocket, IPPROTO_IP, IP_MULTICAST_IF, &any,
				sizeof(any)) != 0)
			__sync_fetch_and_add(&sErrors, 1);
		__sync_fetch_and_add(&sSets, 2);
	}
	return NULL;
}


static void*
reader(void* cookie)
{
	while (!sStop) {
		struct in_addr value;
		socklen_t length = sizeof(value);
		if (getsockopt(sSocket, IPPROTO_IP, IP_MULTICAST_IF, &value,
				&length) != 0) {
			__sync_fetch_and_add(&sErrors, 1);
			continue;
		}
		__sync_fetch_and_add(&sReads, 1);
		if (value.s_addr != htonl(INADDR_ANY)
			&& value.s_addr != sLocal.s_addr) {
			if (__sync_fetch_and_add(&sBad, 1) == 0)
				sFirstBad = ntohl(value.s_addr);
		}
	}
	return NULL;
}


int
main(int argc, char** argv)
{
	int seconds = argc > 2 ? atoi(argv[2]) : 30;
	int readers = argc > 3 ? atoi(argv[3]) : 3;
	pthread_t threads[17];
	int i;

	if (readers < 1 || readers > 16)
		readers = 3;
	inet_pton(AF_INET, argc > 1 ? argv[1] : "192.168.250.133", &sLocal);
	sSocket = socket(AF_INET, SOCK_DGRAM, 0);
	if (sSocket < 0) {
		perror("socket");
		return 2;
	}

	pthread_create(&threads[0], NULL, setter, NULL);
	for (i = 1; i <= readers; i++)
		pthread_create(&threads[i], NULL, reader, NULL);
	sleep(seconds);
	sStop = 1;
	for (i = 0; i <= readers; i++)
		pthread_join(threads[i], NULL);

	printf("mcif_race: %ld sets, %ld reads, %ld errors, %ld bad values",
		sSets, sReads, sErrors, sBad);
	if (sBad > 0)
		printf(" (first 0x%08x)", sFirstBad);
	printf("\n");
	return sBad > 0 ? 1 : 0;
}
