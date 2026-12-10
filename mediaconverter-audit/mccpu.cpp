/*
 * Copyright 2026, Alan Shearer.
 * Distributed under the terms of the MIT License.
 *
 * mccpu: sample a team's CPU use. Every interval prints how many CPUs' worth of time the team used
 * (user + kernel) and its busiest threads; at the end the totals.
 * usage: mccpu <team id | name substring> [interval ms (1000)] [max seconds (3600)]
 */
#include <OS.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <map>
#include <string>
#include <vector>
#include <algorithm>

static team_id
find_team(const char* what)
{
	char* end;
	long id = strtol(what, &end, 10);
	if (*end == '\0')
		return (team_id)id;
	int32 cookie = 0;
	team_info info;
	while (get_next_team_info(&cookie, &info) == B_OK) {
		if (strstr(info.args, what) != NULL && strstr(info.args, "mccpu") == NULL)
			return info.team;
	}
	return -1;
}

int
main(int argc, char** argv)
{
	if (argc < 2) {
		fprintf(stderr, "usage: mccpu <team id | name> [interval ms] [max s]\n");
		return 1;
	}
	bigtime_t interval = (argc > 2 ? atoi(argv[2]) : 1000) * 1000LL;
	bigtime_t maxTime = (argc > 3 ? atoi(argv[3]) : 3600) * 1000000LL;
	system_info sys;
	get_system_info(&sys);

	team_id team = -1;
	bigtime_t waitStart = system_time();
	while ((team = find_team(argv[1])) < 0) {
		if (system_time() - waitStart > 30000000LL) {
			fprintf(stderr, "no team %s\n", argv[1]);
			return 1;
		}
		snooze(20000);
	}
	printf("team %" B_PRId32 " (%s), %" B_PRIu32 " CPUs\n", team, argv[1], sys.cpu_count);

	std::map<thread_id, bigtime_t> last;
	std::map<thread_id, std::string> names;
	std::map<thread_id, bigtime_t> total;
	bigtime_t start = system_time(), prev = start;
	double peak = 0;
	while (system_time() - start < maxTime) {
		snooze(interval);
		bigtime_t now = system_time();
		int32 cookie = 0;
		thread_info t;
		std::vector<std::pair<bigtime_t, thread_id> > used;
		bigtime_t sum = 0;
		bool any = false;
		while (get_next_thread_info(team, &cookie, &t) == B_OK) {
			any = true;
			bigtime_t cpu = t.user_time + t.kernel_time;
			bigtime_t d = cpu - (last.count(t.thread) ? last[t.thread] : 0);
			if (!last.count(t.thread))
				d = 0;
			last[t.thread] = cpu;
			names[t.thread] = t.name;
			total[t.thread] = cpu;
			sum += d;
			if (d > 0)
				used.push_back(std::make_pair(d, t.thread));
		}
		if (!any)
			break;
		double cpus = (double)sum / (now - prev);
		peak = std::max(peak, cpus);
		std::sort(used.rbegin(), used.rend());
		printf("%6.1f s  %4.2f CPUs ", (now - start) / 1e6, cpus);
		for (size_t i = 0; i < used.size() && i < 5; i++)
			printf(" | %s %.0f%%", names[used[i].second].c_str(), 100.0 * used[i].first / (now - prev));
		printf("\n");
		fflush(stdout);
		prev = now;
	}
	bigtime_t all = 0;
	std::vector<std::pair<bigtime_t, thread_id> > tot;
	for (std::map<thread_id, bigtime_t>::iterator it = total.begin(); it != total.end(); ++it) {
		all += it->second;
		tot.push_back(std::make_pair(it->second, it->first));
	}
	std::sort(tot.rbegin(), tot.rend());
	printf("total %.2f CPU s over %.1f s wall = %.2f CPUs average, peak %.2f; threads:", all / 1e6,
		(prev - start) / 1e6, (double)all / (prev - start), peak);
	for (size_t i = 0; i < tot.size() && i < 6; i++)
		printf(" | %s %.2f s", names[tot[i].second].c_str(), tot[i].first / 1e6);
	printf("\n");
	return 0;
}
