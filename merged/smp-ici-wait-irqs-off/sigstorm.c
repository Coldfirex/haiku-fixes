/*
 * sigstorm: flood signals at threads that are running on other CPUs.
 * Each signal to a running thread sends an async ICI (signal_interrupt_thread
 * -> call_single_cpu), taken from the small ICI message pool with the
 * team's signal_lock held (interrupts off).
 *
 * usage: sigstorm <seconds> <spinners> <senders>
 */
#include <pthread.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
#include <OS.h>

static volatile int sStop;
static volatile int64 sHandled;
static pthread_t sSpinner[64];
static int sSpinners;
static int64 sSent[64];

static void
handler(int sig)
{
	atomic_add64((int64*)&sHandled, 1);
}

static void*
spinner(void* arg)
{
	while (!sStop)
		;
	return NULL;
}

static void*
sender(void* arg)
{
	int index = (int)(intptr_t)arg;
	unsigned seed = index * 7919 + 1;
	while (!sStop) {
		pthread_kill(sSpinner[rand_r(&seed) % sSpinners], SIGUSR1);
		sSent[index]++;
	}
	return NULL;
}

int
main(int argc, char** argv)
{
	int seconds = argc > 1 ? atoi(argv[1]) : 30;
	sSpinners = argc > 2 ? atoi(argv[2]) : 4;
	int senders = argc > 3 ? atoi(argv[3]) : 4;
	if (sSpinners < 1 || sSpinners > 64 || senders < 1 || senders > 64)
		return 2;

	struct sigaction sa = { 0 };
	sa.sa_handler = handler;
	sigaction(SIGUSR1, &sa, NULL);

	pthread_t send[64];
	for (int i = 0; i < sSpinners; i++)
		pthread_create(&sSpinner[i], NULL, spinner, NULL);
	for (int i = 0; i < senders; i++)
		pthread_create(&send[i], NULL, sender, (void*)(intptr_t)i);

	for (int s = 0; s < seconds; s++) {
		sleep(1);
		int64 sent = 0;
		for (int i = 0; i < senders; i++)
			sent += sSent[i];
		printf("%3d s: sent %lld, handled %lld\n", s + 1, (long long)sent,
			(long long)sHandled);
		fflush(stdout);
	}
	sStop = 1;
	for (int i = 0; i < senders; i++)
		pthread_join(send[i], NULL);
	for (int i = 0; i < sSpinners; i++)
		pthread_join(sSpinner[i], NULL);
	printf("RESULT: done\n");
	return 0;
}
