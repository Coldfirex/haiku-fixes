/* nvprobe <dir> <seconds> <out.csv>: every 100 ms, time a small metadata
   operation on another volume (create + write 1 byte + close + unlink, which
   is a journal transaction there) and a stat(); write one CSV line per probe
   and print a summary. Used to see whether stalls on a slow USB volume also
   stall a different disk (#15585). */
#include <OS.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/stat.h>
#include <string.h>
#include <unistd.h>

/* With NVPROBE_KDL=1 in the environment, a watchdog enters the kernel
   debugger once when a probe operation takes longer than 3 s, prints the
   backtraces of the probe and of the threads that may hold it up, and
   continues (no keyboard needed; the output goes to the syslog). */
extern status_t _kern_kernel_debugger(const char* message);

static volatile bigtime_t sOpStart = 0;
static thread_id sProbeThread;

static void
add_threads(char* commands, size_t size, const char* name)
{
	int32 teamCookie = 0;
	team_info team;
	while (get_next_team_info(&teamCookie, &team) == B_OK) {
		int32 cookie = 0;
		thread_info thread;
		while (get_next_thread_info(team.team, &cookie, &thread) == B_OK) {
			if (strncmp(thread.name, name, strlen(name)) != 0)
				continue;
			char command[32];
			snprintf(command, sizeof(command), "bt %d; ", (int)thread.thread);
			if (strlen(commands) + strlen(command) + 16 < size)
				strcat(commands, command);
		}
	}
}

static status_t
watchdog(void* data)
{
	while (true) {
		snooze(250000);
		bigtime_t start = sOpStart;
		if (start == 0 || system_time() - start < 3000000)
			continue;

		char commands[480];
		snprintf(commands, sizeof(commands), "nvprobe stall @!bt %d; ",
			(int)sProbeThread);
		add_threads(commands, sizeof(commands), "sync");
		add_threads(commands, sizeof(commands), "dd");
		add_threads(commands, sizeof(commands), "page writer");
		add_threads(commands, sizeof(commands), "block notifier");
		add_threads(commands, sizeof(commands), "bfs log flusher");
		strcat(commands, "continue");
		_kern_kernel_debugger(commands);
		return 0;
	}
}

int
main(int argc, char** argv)
{
	if (argc != 4) {
		fprintf(stderr, "usage: %s <dir> <seconds> <out.csv>\n", argv[0]);
		return 1;
	}
	sProbeThread = find_thread(NULL);
	if (getenv("NVPROBE_KDL") != NULL)
		resume_thread(spawn_thread(watchdog, "nvprobe watchdog",
			B_URGENT_DISPLAY_PRIORITY, NULL));
	const char* dir = argv[1];
	bigtime_t end = system_time() + (bigtime_t)atoi(argv[2]) * 1000000;
	FILE* out = fopen(argv[3], "w");
	if (out == NULL)
		return 1;
	fprintf(out, "time_s,create_ms,stat_ms\n");

	char path[1024], stopFile[1024];
	snprintf(stopFile, sizeof(stopFile), "%s/stop", dir);
	unlink(stopFile);
	bigtime_t start = system_time(), maxCreate = 0, maxStat = 0;
	int count = 0, over100 = 0, over1s = 0;
	while (system_time() < end && access(stopFile, F_OK) != 0) {
		snprintf(path, sizeof(path), "%s/probe-%d", dir, count);
		bigtime_t t = system_time();
		sOpStart = t;
		int fd = open(path, O_CREAT | O_TRUNC | O_WRONLY, 0644);
		if (fd >= 0) {
			write(fd, "x", 1);
			close(fd);
		}
		unlink(path);
		sOpStart = 0;
		bigtime_t create = system_time() - t;

		struct stat st;
		t = system_time();
		stat(dir, &st);
		bigtime_t statTime = system_time() - t;

		fprintf(out, "%.3f,%.1f,%.1f\n", (t - start) / 1e6, create / 1e3,
			statTime / 1e3);
		if (create > maxCreate)
			maxCreate = create;
		if (statTime > maxStat)
			maxStat = statTime;
		if (create > 100000)
			over100++;
		if (create > 1000000)
			over1s++;
		count++;
		snooze(100000);
	}
	fclose(out);
	printf("probe %s: %d probes, create max %.0f ms, >100 ms: %d, >1 s: %d; "
		"stat max %.0f ms\n", dir, count, maxCreate / 1e3, over100, over1s,
		maxStat / 1e3);
	return 0;
}
