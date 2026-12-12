/*
 * libnetservices2 audit tests (services-kit-audit/README.md, part 2).
 * Usage: nstest <test>
 * A small server thread on 127.0.0.1 answers according to the test.
 * Build with -std=gnu++17 (modern gcc only, like the library).
 */

#include <arpa/inet.h>
#include <netinet/in.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>

#include <memory>

#include <DataIO.h>
#include <OS.h>
#include <String.h>
#include <Url.h>

#include <ErrorsExt.h>
#include <HttpFields.h>
#include <HttpRequest.h>
#include <HttpResult.h>
#include <HttpSession.h>

using namespace BPrivate::Network;


static int sPort;
static const char* sMode;
static int32 sConnections;


static void
answer(int fd, const BString& request)
{
	BString path;
	int32 sp1 = request.FindFirst(' ');
	int32 sp2 = request.FindFirst(' ', sp1 + 1);
	request.CopyInto(path, sp1 + 1, sp2 - sp1 - 1);

	BString reply;
	if (strcmp(sMode, "redirloop") == 0) {
		reply.SetToFormat("HTTP/1.1 302 Found\r\nLocation: %s\r\n"
			"Content-Length: 0\r\n\r\n", path == "/a" ? "/b" : "/a");
	} else if (strcmp(sMode, "longheader") == 0) {
		BString value;
		for (int i = 0; i < 9000; i++)
			value << 'x';
		reply << "HTTP/1.1 200 OK\r\nX-Long: " << value
			<< "\r\nContent-Length: 2\r\n\r\nok";
	} else if (strcmp(sMode, "emptyvalue") == 0) {
		reply = "HTTP/1.1 200 OK\r\nX-Empty:\r\nContent-Length: 2\r\n\r\nok";
	} else if (strcmp(sMode, "early103") == 0) {
		reply = "HTTP/1.1 103 Early Hints\r\nLink: </s.css>; rel=preload\r\n\r\n"
			"HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\nok";
	} else {
		reply = "HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\nok";
	}
	send(fd, reply.String(), reply.Length(), 0);
}


static status_t
server_thread(void* data)
{
	int listenFd = (int)(addr_t)data;
	while (true) {
		int fd = accept(listenFd, NULL, NULL);
		if (fd < 0)
			return B_OK;
		atomic_add(&sConnections, 1);
		BString request;
		char buffer[4096];
		while (request.FindFirst("\r\n\r\n") < 0) {
			ssize_t n = recv(fd, buffer, sizeof(buffer), 0);
			if (n <= 0)
				break;
			request.Append(buffer, n);
		}
		if (strcmp(sMode, "shortbody") == 0) {
			// Never answer the first (short body) request: the client
			// should fail on its own side. Answer later ones normally.
			if (request.StartsWith("POST")) {
				snooze(30000000);
				close(fd);
				continue;
			}
		}
		answer(fd, request);
		shutdown(fd, SHUT_RDWR);
		close(fd);
	}
}


static void
start_server(const char* mode)
{
	sMode = mode;
	int fd = socket(AF_INET, SOCK_STREAM, 0);
	int one = 1;
	setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &one, sizeof(one));
	sockaddr_in addr;
	memset(&addr, 0, sizeof(addr));
	addr.sin_len = sizeof(addr);
	addr.sin_family = AF_INET;
	addr.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
	if (bind(fd, (sockaddr*)&addr, sizeof(addr)) != 0 || listen(fd, 8) != 0) {
		perror("server");
		exit(2);
	}
	socklen_t len = sizeof(addr);
	getsockname(fd, (sockaddr*)&addr, &len);
	sPort = ntohs(addr.sin_port);
	resume_thread(spawn_thread(server_thread, "server", B_NORMAL_PRIORITY,
		(void*)(addr_t)fd));
}


static BUrl
url_for(const char* path)
{
	BString s;
	s.SetToFormat("http://127.0.0.1:%d%s", sPort, path);
	return BUrl(s.String(), false);
}


// Waits up to timeout for the result, then prints its status or error.
static void
report(const char* label, BHttpResult& result, bigtime_t timeout)
{
	bigtime_t end = system_time() + timeout;
	while (!result.IsCompleted() && system_time() < end)
		snooze(20000);
	if (!result.IsCompleted()) {
		printf("%s: not completed after %" B_PRId64 " s (server saw %" B_PRId32
			" connections)\n", label, timeout / 1000000, sConnections);
		return;
	}
	try {
		const BHttpStatus& status = result.Status();
		printf("%s: status %d %s", label, status.code, status.text.String());
		const BHttpBody& body = result.Body();
		if (body.text)
			printf(", body '%s'", body.text->String());
		printf(" (server saw %" B_PRId32 " connections)\n", sConnections);
	} catch (const BError& e) {
		printf("%s: error: %s (server saw %" B_PRId32 " connections)\n", label,
			e.DebugMessage().String(), sConnections);
	}
}


static int32
count_sems()
{
	sem_info info;
	int32 cookie = 0, n = 0;
	while (get_next_sem_info(B_CURRENT_TEAM, &cookie, &info) == B_OK)
		n++;
	return n;
}


int
main(int argc, char** argv)
{
	if (argc < 2) {
		fprintf(stderr, "usage: %s redirloop|shortbody|longheader|emptyvalue|"
			"early103|semleak\n", argv[0]);
		return 1;
	}
	setvbuf(stdout, NULL, _IOLBF, 0);
	const char* t = argv[1];
	start_server(t);
	BHttpSession session;

	if (strcmp(t, "redirloop") == 0) {
		BHttpRequest request(url_for("/a"));
		request.SetMaxRedirections(3);
		BHttpResult result = session.Execute(std::move(request));
		report("A->B->A redirects, limit 3", result, 5000000);
		session.Cancel(result);
	} else if (strcmp(t, "shortbody") == 0) {
		static char data[10] = "123456789";
		BHttpRequest request(url_for("/post"));
		request.SetMethod(BHttpMethod::Post);
		request.SetRequestBody(std::make_unique<BMemoryIO>(data, 10),
			"text/plain", 100);
		BHttpResult result = session.Execute(std::move(request));
		snooze(500000);
		BHttpRequest second(url_for("/get"));
		BHttpResult result2 = session.Execute(std::move(second));
		report("second request after a 10-byte body declared as 100", result2,
			5000000);
		report("short-body request", result, 1000000);
		thread_info info;
		int32 cookie = 0;
		while (get_next_thread_info(B_CURRENT_TEAM, &cookie, &info) == B_OK) {
			if (strstr(info.name, "data") != NULL
				|| strstr(info.name, "Data") != NULL) {
				bigtime_t before = info.user_time + info.kernel_time;
				snooze(1000000);
				get_thread_info(info.thread, &info);
				printf("thread '%s': %" B_PRId64 " ms CPU in the last second\n",
					info.name,
					(info.user_time + info.kernel_time - before) / 1000);
			}
		}
		// Do not wait for the session to shut down: it may never end.
		fflush(stdout);
		_exit(0);
	} else if (strcmp(t, "semleak") == 0) {
		int32 before = count_sems();
		for (int i = 0; i < 200; i++) {
			BHttpRequest request(url_for("/"));
			BHttpResult result = session.Execute(std::move(request));
			try {
				result.Body();
			} catch (const BError& e) {
				printf("request %d: %s\n", i, e.DebugMessage().String());
				break;
			}
		}
		printf("semaphores: %" B_PRId32 " before, %" B_PRId32
			" after 200 completed requests\n", before, count_sems());
	} else {
		BHttpRequest request(url_for("/"));
		BHttpResult result = session.Execute(std::move(request));
		report(t, result, 5000000);
	}
	fflush(stdout);
	_exit(0);
}
