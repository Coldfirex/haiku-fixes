/* portscan: list ports whose first queued message comes from a team that no longer exists. */
#include <OS.h>
#include <stdio.h>
#include <string.h>
int main(void)
{
	int32 teamCookie = 0, found = 0, ports = 0;
	team_info team;
	while (get_next_team_info(&teamCookie, &team) == B_OK) {
		int32 cookie = 0;
		port_info info;
		while (get_next_port_info(team.team, &cookie, &info) == B_OK) {
			port_message_info message;
			team_info sender;
			ports++;
			if (info.queue_count == 0)
				continue;
			if (get_port_message_info_etc(info.port, &message, B_RELATIVE_TIMEOUT, 0) != B_OK)
				continue;
			if (get_team_info(message.sender_team, &sender) == B_OK)
				continue;
			printf("port %d '%s' (team %d '%s'): %d queued, first from dead team %d, %ld bytes\n",
				(int)info.port, info.name, (int)team.team, team.args, (int)info.queue_count,
				(int)message.sender_team, (long)message.size);
			found++;
		}
	}
	printf("%d ports checked, %d with a first message from a dead team\n", (int)ports, (int)found);
	return 0;
}
