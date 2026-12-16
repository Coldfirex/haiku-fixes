/*
 * libnetservices2 audit tests (services-kit-audit/README.md, part 2).
 * Usage: nstest <test>
 * A small server thread on 127.0.0.1 answers according to the test.
 * Build with -std=gnu++17 (modern gcc only, like the library).
 */

#include <arpa/inet.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>

#include <memory>
#include <string>
#include <vector>

#include <zlib.h>

#include <DataIO.h>
#include <OS.h>
#include <String.h>
#include <Url.h>

#include <ErrorsExt.h>
#include <ExclusiveBorrow.h>
#include <HttpFields.h>
#include <HttpRequest.h>
#include <HttpResult.h>
#include <HttpSession.h>
#include <HttpTime.h>
#include <NetServicesDefs.h>

#include <locale.h>

using namespace BPrivate::Network;
using namespace std::literals;


static int sPort;
static const char* sMode;
static int32 sConnections;
static BString sLog;
static int sZipMiB = 70;
	// "Host / Authorization" of each request the server saw


static BString
header_value(const BString& request, const char* name)
{
	BString key;
	key << "\r\n" << name << ": ";
	int32 start = request.IFindFirst(key);
	if (start < 0)
		return "(none)";
	start += key.Length();
	BString value;
	request.CopyInto(value, start, request.FindFirst("\r\n", start) - start);
	return value;
}


// gzip stream of size zero bytes
static std::string
make_gzip(size_t size)
{
	z_stream z;
	memset(&z, 0, sizeof(z));
	deflateInit2(&z, 9, Z_DEFLATED, 31, 8, Z_DEFAULT_STRATEGY);
	static char zeros[65536];
	static char out[65536];
	std::string result;
	size_t left = size;
	int flush;
	do {
		size_t n = left < sizeof(zeros) ? left : sizeof(zeros);
		left -= n;
		flush = left == 0 ? Z_FINISH : Z_NO_FLUSH;
		z.next_in = (Bytef*)zeros;
		z.avail_in = n;
		do {
			z.next_out = (Bytef*)out;
			z.avail_out = sizeof(out);
			deflate(&z, flush);
			result.append(out, sizeof(out) - z.avail_out);
		} while (z.avail_out == 0);
	} while (flush != Z_FINISH);
	deflateEnd(&z);
	return result;
}


static void
answer(int fd, const BString& request)
{
	BString path;
	int32 sp1 = request.FindFirst(' ');
	int32 sp2 = request.FindFirst(' ', sp1 + 1);
	request.CopyInto(path, sp1 + 1, sp2 - sp1 - 1);

	BString reply;
	if (strcmp(sMode, "urlsplit") == 0) {
		sLog << "  injected X-Injected line: "
			<< (request.FindFirst("\r\nX-Injected: yes") >= 0 ? "yes" : "no") << "\n";
	}
	if (strcmp(sMode, "redirftp") == 0 && path == "/a") {
		reply = "HTTP/1.1 302 Found\r\nLocation: ftp://127.0.0.1/x\r\n"
			"Content-Length: 0\r\n\r\n";
	} else if (strcmp(sMode, "redirctl") == 0 && path == "/a") {
		reply = "HTTP/1.1 302 Found\r\nLocation: /b\001c\r\n"
			"Content-Length: 0\r\n\r\n";
	} else if (strcmp(sMode, "redirloop") == 0) {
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
	} else if (strcmp(sMode, "authsame") == 0 && path == "/start") {
		reply = "HTTP/1.1 302 Found\r\nLocation: /target\r\n"
			"Content-Length: 0\r\n\r\n";
	} else if ((strcmp(sMode, "authredirect") == 0
			|| strcmp(sMode, "fieldredirect") == 0) && path == "/start") {
		reply.SetToFormat("HTTP/1.1 302 Found\r\n"
			"Location: http://localhost:%d/target\r\n"
			"Content-Length: 0\r\n\r\n", sPort);
	} else if (strcmp(sMode, "bigzip") == 0) {
		// sZipMiB MiB of zeros, gzip compressed
		std::string body = make_gzip(sZipMiB * 1024 * 1024);
		reply.SetToFormat("HTTP/1.1 200 OK\r\nContent-Encoding: gzip\r\n"
			"Content-Length: %zu\r\n\r\n", body.size());
		send(fd, reply.String(), reply.Length(), 0);
		send(fd, body.data(), body.size(), 0);
		return;
	} else if (strcmp(sMode, "redironce") == 0 && path == "/a") {
		reply = "HTTP/1.1 302 Found\r\nLocation: /b\r\nContent-Length: 0\r\n\r\n";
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
		sLog << "  request " << sConnections << ": Host "
			<< header_value(request, "Host") << ", Authorization "
			<< header_value(request, "Authorization");
		if (strcmp(sMode, "fieldredirect") == 0) {
			sLog << ", Cookie " << header_value(request, "Cookie") << ", X-Other "
				<< header_value(request, "X-Other");
		}
		sLog << "\n";
		if (strcmp(sMode, "trickle") == 0) {
			// B25: 10 body bytes, one every 0.5 s (5 s in all).
			const char* head = "HTTP/1.1 200 OK\r\nContent-Length: 10\r\n\r\n";
			send(fd, head, strlen(head), 0);
			for (int i = 0; i < 10; i++) {
				snooze(500000);
				send(fd, "0123456789" + i, 1, 0);
			}
			snooze(1000000);
			close(fd);
			continue;
		}
		if (strcmp(sMode, "cancelslot") == 0) {
			// B23: hold every connection open, never answer.
			continue;
		}
		if (strcmp(sMode, "stall") == 0) {
			// Headers and 2 of 10 body bytes, then nothing for 30 s.
			const char* part = "HTTP/1.1 200 OK\r\nContent-Length: 10\r\n\r\nok";
			send(fd, part, strlen(part), 0);
			snooze(30000000);
			close(fd);
			continue;
		}
		if (strcmp(sMode, "shortbody") == 0) {
			// Never answer the first (short body) request: the client
			// should fail on its own side. Keep its connection open (the fd
			// is left behind) and go on accepting, so that later requests are
			// answered normally and show whether the session still works.
			if (request.StartsWith("POST"))
				continue;
		}
		if (strcmp(sMode, "late103") == 0) {
			// The 103 and the final response in separate writes, 300 ms apart,
			// so the client reads them separately.
			const char* hint = "HTTP/1.1 103 Early Hints\r\n"
				"Link: </s.css>; rel=preload\r\n\r\n";
			const char* final = "HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\nok";
			send(fd, hint, strlen(hint), 0);
			snooze(300000);
			send(fd, final, strlen(final), 0);
			shutdown(fd, SHUT_RDWR);
			close(fd);
			continue;
		}
		if (strcmp(sMode, "slowupload") == 0) {
			// Read nothing of the body for 2 s, so the client's socket buffer
			// fills and its writes block; then read it all and report the size.
			snooze(2000000);
			int32 headerEnd = request.FindFirst("\r\n\r\n") + 4;
			long total = atol(header_value(request, "Content-Length").String());
			long got = request.Length() - headerEnd;
			while (got < total) {
				ssize_t n = recv(fd, buffer, sizeof(buffer), 0);
				if (n <= 0)
					break;
				got += n;
			}
			BString body;
			body << "got " << got;
			BString r;
			r << "HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nContent-Length: "
				<< body.Length() << "\r\n\r\n" << body;
			send(fd, r.String(), r.Length(), 0);
			shutdown(fd, SHUT_RDWR);
			close(fd);
			continue;
		}
		if (strcmp(sMode, "chunkcl") == 0) {
			// Chunked body "x" with a Content-Length that does not match
			// (the unit test's /valid/chunked-with-content-length). Like the
			// test's Python server, keep the connection open afterwards.
			const char* r = "HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n"
				"Content-Length: 99\r\n\r\n1\r\nx\r\n0\r\n\r\n";
			send(fd, r, strlen(r), 0);
			snooze(3000000);
			close(fd);
			continue;
		}
		if (strcmp(sMode, "sockclosed") == 0 || strcmp(sMode, "sockreuse") == 0
			|| strcmp(sMode, "datasem") == 0
			|| strcmp(sMode, "controlsem") == 0
			|| strcmp(sMode, "quitqueue") == 0) {
			// B24: /hold is never answered, /slow after 1.5 s, /slowredir is a
			// redirect after 1.5 s
			if (request.StartsWith("GET /hold"))
				continue;
			if (request.StartsWith("GET /slow"))
				snooze(1500000);
			if (request.StartsWith("GET /slowredir")) {
				const char* r = "HTTP/1.1 302 Found\r\nLocation: /b\r\n"
					"Content-Length: 0\r\n\r\n";
				send(fd, r, strlen(r), 0);
				shutdown(fd, SHUT_RDWR);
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
	// BNetworkAddress prefers IPv6, so "localhost" may resolve to ::1: serve
	// the same port there too.
	int fd6 = socket(AF_INET6, SOCK_STREAM, 0);
	if (fd6 >= 0) {
		setsockopt(fd6, SOL_SOCKET, SO_REUSEADDR, &one, sizeof(one));
		setsockopt(fd6, IPPROTO_IPV6, IPV6_V6ONLY, &one, sizeof(one));
		sockaddr_in6 addr6;
		memset(&addr6, 0, sizeof(addr6));
		addr6.sin6_len = sizeof(addr6);
		addr6.sin6_family = AF_INET6;
		addr6.sin6_addr = in6addr_loopback;
		addr6.sin6_port = htons(sPort);
		if (bind(fd6, (sockaddr*)&addr6, sizeof(addr6)) == 0
			&& listen(fd6, 8) == 0) {
			resume_thread(spawn_thread(server_thread, "server6",
				B_NORMAL_PRIORITY, (void*)(addr_t)fd6));
		} else {
			perror("server ::1");
			close(fd6);
		}
	}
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
		printf("%s: error%s: %s (server saw %" B_PRId32 " connections)\n", label,
			dynamic_cast<const BNetworkRequestError*>(&e) != NULL
				? " (BNetworkRequestError)" : "",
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


// The lowest socket connected to the test server
static int
find_client_socket()
{
	for (int fd = 3; fd < 256; fd++) {
		sockaddr_in addr;
		socklen_t len = sizeof(addr);
		if (getpeername(fd, (sockaddr*)&addr, &len) == 0
			&& addr.sin_family == AF_INET && ntohs(addr.sin_port) == sPort)
			return fd;
	}
	printf("no client socket\n");
	_exit(1);
}


static BHttpResult
get(BHttpSession& session, const char* path)
{
	BHttpRequest request(url_for(path));
	return session.Execute(std::move(request));
}


static status_t
delete_session(void* session)
{
	delete (BHttpSession*)session;
	return B_OK;
}


static void
delete_and_wait(BHttpSession* session)
{
	thread_id thread = spawn_thread(delete_session, "delete session",
		B_NORMAL_PRIORITY, session);
	resume_thread(thread);
	status_t result;
	status_t status = wait_for_thread_etc(thread, B_RELATIVE_TIMEOUT, 5000000,
		&result);
	printf("session deleted: %s\n", status == B_OK ? "yes" : "NO, still waiting");
}


int
main(int argc, char** argv)
{
	if (argc < 2) {
		fprintf(stderr, "usage: %s redirloop|shortbody|longheader|emptyvalue|"
			"early103|semleak|authredirect|authsame|fieldredirect|b64auth|movefield|stall|\n"
			"quitstress|sockclosed|sockreuse|datasem|controlsem|quitqueue|longurl|bigzip|locale|redironce|b64|chunkcl|slowupload|late103|redirftp|redirctl|urlsplit|cancelslot|trickle\n", argv[0]);
		return 1;
	}
	setvbuf(stdout, NULL, _IOLBF, 0);
	const char* t = argv[1];
	start_server(t);
	BHttpSession session;

	if (strcmp(t, "sockreuse") == 0) {
		// Review of #1537: the number of a socket closed behind the session's
		// back is reused at once; the session must not close the new file.
		int kept = 0;
		int same = 0;
		for (int i = 0; i < 20; i++) {
			BHttpResult a = get(session, "/hold");
			snooze(100000);
			int fd = find_client_socket();
			close(fd);
			int file = open("/dev/null", O_RDWR);
			if (file == fd)
				same++;
			bool ended = false;
			try {
				a.Status();
			} catch (BError&) {
				ended = true;
			}
			snooze(50000);
			if (ended && fcntl(file, F_GETFD) != -1)
				kept++;
			close(file);
		}
		printf("number reused: %d of 20, file still open: %d of 20\n", same, kept);
		fflush(stdout);
		_exit(0);
	}
	if (strcmp(t, "sockclosed") == 0) {
		// B24: the socket of one request is closed behind the session's back.
		// Only that request may fail; its connection slot (2 per host) is
		// free again for the third request.
		BHttpResult a = get(session, "/hold");
		snooze(300000);
		BHttpResult b = get(session, "/hold2");
		snooze(300000);
		close(find_client_socket());
		report("A, socket closed (should end: SystemError)", a, 3000000);
		BHttpResult c = get(session, "/c");
		report("C, new (should be 200)", c, 3000000);
		report("B, other request (should still be waiting)", b, 1000000);
		fflush(stdout);
		_exit(0);
	} else if (strcmp(t, "datasem") == 0 || strcmp(t, "controlsem") == 0) {
		// B24: one of the session's semaphores is deleted, its thread ends.
		bool data = strcmp(t, "datasem") == 0;
		BHttpSession* broken = new BHttpSession();
		// "session" has semaphores with the same names, created earlier; the
		// cookie order is not documented, so leave only one candidate
		sem_id sem = -1;
		sem_info info;
		int32 cookie = 0;
		while (get_next_sem_info(B_CURRENT_TEAM, &cookie, &info) == B_OK) {
			if (strcmp(info.name, data ? "http:data" : "http:control") == 0
				&& info.sem > sem)
				sem = info.sem;
		}
		BHttpResult a = get(*broken, data ? "/hold" : "/slow");
		snooze(300000);
		BHttpResult b = get(*broken, data ? "/hold2" : "/slowredir");
		snooze(300000);
		BHttpResult queued = get(*broken, "/queued");
		snooze(100000);
		printf("delete_sem: %s\n", strerror(delete_sem(sem)));
		snooze(300000);
		report("queued (should end: SystemError)", queued, 3000000);
		report(data ? "A, connected (should end: SystemError)"
			: "A, connected (should be 200)", a, 6000000);
		report(data ? "B, connected (should end: SystemError)"
			: "B, redirected (should end: SystemError)", b, 6000000);
		BHttpResult c = get(*broken, "/c");
		report("C, new (should end: SystemError)", c, 3000000);
		delete_and_wait(broken);
		BHttpResult d = get(session, "/d");
		report("D, other session (should be 200)", d, 5000000);
		fflush(stdout);
		_exit(0);
	} else if (strcmp(t, "quitstress") == 0) {
		// Sessions deleted while their requests are in any state: every
		// result must be completed afterwards.
		const int rounds = argc > 2 ? atoi(argv[2]) : 300;
		int ok = 0, canceled = 0, other = 0, lost = 0;
		for (int i = 0; i < rounds; i++) {
			BHttpSession* dying = new BHttpSession();
			dying->SetMaxConnectionsPerHost(8);
			std::vector<BHttpResult> results;
			for (int j = 0; j < 6; j++)
				results.push_back(get(*dying, "/a"));
			snooze(rand() % 4000);
			delete dying;
			for (auto& result: results) {
				if (!result.IsCompleted()) {
					lost++;
					continue;
				}
				try {
					result.Body();
					ok++;
				} catch (const BNetworkRequestError& e) {
					if (e.Type() == BNetworkRequestError::Canceled)
						canceled++;
					else
						other++;
				}
			}
		}
		printf("%d sessions, 6 requests each: %d answered, %d canceled, "
			"%d other errors, %d NEVER COMPLETED\n", rounds, ok, canceled,
			other, lost);
		fflush(stdout);
		_exit(lost != 0);
	} else if (strcmp(t, "quitqueue") == 0) {
		// A request that is connected but not yet seen by the data thread when
		// the session is deleted. The data thread is suspended to hit that.
		BHttpSession* dying = new BHttpSession();
		thread_id dataThread = -1;
		thread_info info;
		int32 cookie = 0;
		while (get_next_thread_info(B_CURRENT_TEAM, &cookie, &info) == B_OK) {
			if (strcmp(info.name, "http:data") == 0 && info.thread > dataThread)
				dataThread = info.thread;
		}
		snooze(200000);
		suspend_thread(dataThread);
		BHttpResult a = get(*dying, "/a");
		snooze(500000);
		thread_id thread = spawn_thread(delete_session, "delete session",
			B_NORMAL_PRIORITY, dying);
		resume_thread(thread);
		snooze(300000);
		resume_thread(dataThread);
		status_t result;
		printf("session deleted: %s\n", wait_for_thread_etc(thread,
			B_RELATIVE_TIMEOUT, 5000000, &result) == B_OK ? "yes" : "NO");
		report("A (should end: Canceled)", a, 3000000);
		fflush(stdout);
		_exit(0);
	} else if (strcmp(t, "chunkcl") == 0) {
		BHttpRequest request(url_for("/"));
		BHttpResult result = session.Execute(std::move(request));
		bigtime_t start = system_time();
		try {
			const BHttpBody& body = result.Body();
			printf("chunked + Content-Length 99: after %" B_PRId64 " ms, ",
				(system_time() - start) / 1000);
			if (body.text) {
				printf("body %" B_PRId32 " bytes:", body.text->Length());
				for (int32 i = 0; i < body.text->Length(); i++)
					printf(" %02x", (uint8)body.text->String()[i]);
				printf("\n");
			} else
				printf("no body text\n");
		} catch (const BError& e) {
			printf("chunked + Content-Length 99: after %" B_PRId64 " ms, "
				"error: %s\n", (system_time() - start) / 1000,
				e.DebugMessage().String());
		}
	} else if (strcmp(t, "redirloop") == 0) {
		BHttpRequest request(url_for("/a"));
		request.SetMaxRedirections(3);
		BHttpResult result = session.Execute(std::move(request));
		report("A->B->A redirects, limit 3", result, 5000000);
		session.Cancel(result);
	} else if (strcmp(t, "slowupload") == 0) {
		// A body much larger than the socket buffer, to a server that waits
		// before reading: writes block with the 8 KiB buffer full of unsent data.
		const size_t size = 4 * 1024 * 1024;
		static char data[size];
		memset(data, 'x', size);
		BHttpRequest request(url_for("/post"));
		request.SetMethod(BHttpMethod::Post);
		request.SetRequestBody(std::make_unique<BMemoryIO>(data, size),
			"text/plain", size);
		BHttpResult result = session.Execute(std::move(request));
		report("4 MiB upload to a server that waits 2 s before reading", result,
			20000000);
	} else if (strcmp(t, "redirftp") == 0 || strcmp(t, "redirctl") == 0) {
		// A redirect SetUrl() refuses (ftp:, or a control byte), then a
		// second request to see whether the session still works.
		BHttpRequest request(url_for("/a"));
		BHttpResult result = session.Execute(std::move(request));
		report(t, result, 5000000);
		BHttpRequest second(url_for("/c"));
		BHttpResult result2 = session.Execute(std::move(second));
		report("second request", result2, 5000000);
	} else if (strcmp(t, "urlsplit") == 0) {
		BUrl url = url_for("/a");
		url.SetPath("/a HTTP/1.1\r\nX-Injected: yes\r\nX-Pad: /a");
		try {
			BHttpRequest request(url);
			BHttpResult result = session.Execute(std::move(request));
			report("path with CRLF set with SetPath()", result, 5000000);
		} catch (const BError& e) {
			printf("path with CRLF set with SetPath(): %s: %s\n", e.Message(),
				e.DebugMessage().String());
		}
		printf("server saw:\n%s", sLog.String());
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
	} else if (strcmp(t, "authredirect") == 0 || strcmp(t, "b64auth") == 0) {
		// S13: credentials after a cross-host redirect (127.0.0.1 ->
		// localhost). B27: "u:\xfb\xff" must encode as dTr7/w== (RFC 4648 §4).
		bool redirect = strcmp(t, "authredirect") == 0;
		BHttpRequest request(url_for(redirect ? "/start" : "/"));
		if (redirect)
			request.SetAuthentication({"origuser", "origpass"});
		else
			request.SetAuthentication({"u", "\xfb\xff"});
		BHttpResult result = session.Execute(std::move(request));
		report(t, result, 5000000);
		printf("server saw:\n%s", sLog.String());
	} else if (strcmp(t, "authsame") == 0 || strcmp(t, "fieldredirect") == 0) {
		// S13: a same-origin redirect keeps the credentials; a cross-host one
		// (127.0.0.1 -> localhost) drops Authorization and Cookie fields.
		BHttpRequest request(url_for("/start"));
		if (strcmp(t, "authsame") == 0)
			request.SetAuthentication({"origuser", "origpass"});
		else {
			BHttpFields fields;
			fields.AddField("Authorization"sv, "Bearer secrettoken"sv);
			fields.AddField("Cookie"sv, "sid=secret"sv);
			fields.AddField("X-Other"sv, "kept"sv);
			request.SetFields(fields);
		}
		BHttpResult result = session.Execute(std::move(request));
		report(t, result, 5000000);
		printf("server saw:\n%s", sLog.String());
	} else if (strcmp(t, "locale") == 0) {
		// B35: parse an IMF-fixdate under the C locale and under de_DE
		const char* date = "Sun, 06 Nov 1994 08:49:37 GMT";
		const char* locales[] = {"C", "de_DE.UTF-8", "fr_FR.UTF-8"};
		for (const char* name : locales) {
			const char* set = setlocale(LC_ALL, name);
			BDateTime fixed(BDate(1994, 11, 6), BTime(8, 49, 37));
			printf("locale %s: format_http_time gives \"%s\"\n", name,
				format_http_time(fixed, BHttpTimeFormat::RFC1123).String());
			try {
				BDateTime parsed = parse_http_time(date);
				printf("locale %s (setlocale %s): parsed %04d-%02d-%02d, formatted \"%s\"\n",
					name, set != NULL ? "ok" : "failed", parsed.Date().Year(),
					parsed.Date().Month(), parsed.Date().Day(),
					format_http_time(parsed, BHttpTimeFormat::RFC1123).String());
			} catch (const BError& e) {
				printf("locale %s (setlocale %s): error: %s\n", name,
					set != NULL ? "ok" : "failed", e.DebugMessage().String());
			}
		}
		setlocale(LC_ALL, "C");
	} else if (strcmp(t, "redironce") == 0) {
		// /a redirects once to /b; the redirect should be followed with
		// any limit of 1 or more (int8 counter: 128..255 were negative)
		const uint8 limits[] = {1, 3, 127, 128, 200, 255};
		for (uint8 limit : limits) {
			BHttpRequest request(url_for("/a"));
			request.SetMaxRedirections(limit);
			BHttpResult result = session.Execute(std::move(request));
			BString label;
			label.SetToFormat("one redirect, limit %u", limit);
			report(label.String(), result, 5000000);
		}
	} else if (strcmp(t, "b64") == 0) {
		// B27: encode_to_base64() directly
		const char* inputs[] = {"~~~", "u:\xfb\xff", "Aladdin:open sesame"};
		for (const char* input : inputs) {
			printf("encode_to_base64(\"%s\") = %s\n", input,
				encode_to_base64(input).String());
		}
		printf("expected: fn5+ dTr7/w== QWxhZGRpbjpvcGVuIHNlc2FtZQ==\n");
		BString longInput;
		for (int i = 0; i < 257; i++)
			longInput << 'a';
		BString enc = encode_to_base64(longInput);
		printf("257 bytes: encoded length %" B_PRId32 ", first '=' at %" B_PRId32
			" (expected length 344, first '=' at 343)\n", enc.Length(),
			enc.FindFirst('='));
	} else if (strcmp(t, "movefield") == 0) {
		// B26: move assignment of a field
		BHttpFields::Field a("X-Test", "value");
		BHttpFields::Field b;
		b = std::move(a);
		BHttpFields::Field d("X-Test", "value");
		BHttpFields::Field e(std::move(d));
		printf("move-assigned: name '%.*s' value '%.*s' (expected 'value')\n",
			(int)b.Name().operator std::string_view().size(),
			b.Name().operator std::string_view().data(),
			(int)b.Value().size(), b.Value().data());
		printf("move-constructed: value '%.*s'\n", (int)e.Value().size(),
			e.Value().data());
	} else if (strcmp(t, "trickle") == 0) {
		// B25: a slow but steady body, SetTimeout(2 s), 5 s in all
		BHttpRequest request(url_for("/"));
		request.SetTimeout(2000000);
		bigtime_t start = system_time();
		BHttpResult result = session.Execute(std::move(request));
		report("1 byte per 0.5 s, timeout 2 s", result, 15000000);
		if (result.IsCompleted())
			printf("completed after %" B_PRId64 " ms\n",
				(system_time() - start) / 1000);
		fflush(stdout);
		_exit(0);
	} else if (strcmp(t, "cancelslot") == 0) {
		// B23: a cancel and a new request handled in the same round of the
		// data thread, the new one on a lower socket (the one P freed). The
		// data thread is suspended so that both are queued before it runs.
		BHttpRequest pRequest(url_for("/p"));
		BHttpResult p = session.Execute(std::move(pRequest));
		BHttpRequest cRequest(url_for("/c"));
		BHttpResult c = session.Execute(std::move(cRequest));
		snooze(500000);
		session.Cancel(p);
		report("P, cancelled first", p, 3000000);
		thread_id dataThread = -1;
		thread_info info;
		int32 cookie = 0;
		while (get_next_thread_info(B_CURRENT_TEAM, &cookie, &info) == B_OK) {
			if (strcmp(info.name, "http:data") == 0)
				dataThread = info.thread;
		}
		if (dataThread < 0) {
			printf("no http:data thread\n");
			_exit(1);
		}
		suspend_thread(dataThread);
		BHttpRequest nRequest(url_for("/n"));
		BHttpResult n = session.Execute(std::move(nRequest));
		snooze(500000);
		session.Cancel(c);
		resume_thread(dataThread);
		report("C, asked to cancel (should end: Canceled)", c, 2000000);
		report("N, new (should still be waiting)", n, 2000000);
		fflush(stdout);
		_exit(0);
	} else if (strcmp(t, "stall") == 0) {
		// B25: a server that stops sending after part of the body,
		// with SetTimeout(2 s)
		BHttpRequest request(url_for("/"));
		request.SetTimeout(2000000);
		bigtime_t start = system_time();
		BHttpResult result = session.Execute(std::move(request));
		report("stalled body, timeout 2 s", result, 15000000);
		if (result.IsCompleted())
			printf("completed after %" B_PRId64 " ms\n",
				(system_time() - start) / 1000);
		fflush(stdout);
		_exit(0);
	} else if (strcmp(t, "longurl") == 0) {
		// B19, request side: a 9000-byte path
		BString path("/");
		for (int i = 0; i < 9000; i++)
			path << 'p';
		BHttpRequest request(url_for(path.String()));
		try {
			BHttpResult result = session.Execute(std::move(request));
			report("9000-byte path", result, 5000000);
		} catch (const BError& e) {
			printf("9000-byte path: Execute threw: %s\n",
				e.DebugMessage().String());
		}
	} else if (strcmp(t, "bigzip") == 0) {
		// B28: a gzip body (default 70 MiB) streamed to a target that
		// discards it. Usage: nstest bigzip [MiB]
		if (argc > 2)
			sZipMiB = atoi(argv[2]);
		class CountingIO : public BDataIO {
		public:
			ssize_t Write(const void*, size_t size) override
			{
				total += size;
				return size;
			}
			off_t total = 0;
		};
		CountingIO* counter = new CountingIO;
		BExclusiveBorrow<BDataIO> target(counter);
		BHttpRequest request(url_for("/"));
		BHttpResult result = session.Execute(std::move(request),
			BBorrow<BDataIO>(target));
		BString label;
		label.SetToFormat("%d MiB gzip body to a BDataIO target", sZipMiB);
		report(label.String(), result, 30000000);
		printf("bytes written to the target: %" B_PRIdOFF "\n", counter->total);
	} else {
		BHttpRequest request(url_for("/"));
		BHttpResult result = session.Execute(std::move(request));
		report(t, result, 5000000);
	}
	fflush(stdout);
	_exit(0);
}
