/*
 * Services Kit / BUrl audit tests (services-kit-audit/README.md).
 * Usage: sktest <test>   (see main() for the list)
 * HTTP tests start a small server thread on 127.0.0.1 that answers
 * according to the test and logs every request it gets.
 */

#include <arpa/inet.h>
#include <ctype.h>
#include <errno.h>
#include <netinet/in.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>

#include <DataIO.h>
#include <Country.h>
#include <Directory.h>
#include <File.h>
#include <OS.h>
#include <Path.h>
#include <TypeConstants.h>
#include <String.h>
#include <StringList.h>
#include <Url.h>

#include <HttpAuthentication.h>
#include <HttpForm.h>
#include <HttpRequest.h>
#include <HttpResult.h>
#include <HttpTime.h>
#include <Geolocation.h>
#include <NetworkCookie.h>
#include <NetworkCookieJar.h>
#include <UrlContext.h>
#include <UrlProtocolRoster.h>
#include <UrlRequest.h>

extern "C" {
#include <openssl/md5.h>
#include <openssl/ssl.h>
}

using namespace BPrivate::Network;


// #pragma mark - helpers


static void
hexdump(const char* label, const BString& s)
{
	printf("%s (%" B_PRId32 " bytes): ", label, s.Length());
	for (int32 i = 0; i < s.Length(); i++) {
		unsigned char c = s.ByteAt(i);
		if (c >= 0x20 && c < 0x7f && c != '\\')
			putchar(c);
		else
			printf("\\x%02x", c);
	}
	putchar('\n');
}


// #pragma mark - test server


static int sPort;
static const char* sMode;
static int32 sConnections;
static BString sLog;
static sem_id sLogLock;


static void
log_request(const BString& request)
{
	acquire_sem(sLogLock);
	sLog << "--- request " << sConnections << "\n" << request;
	release_sem(sLogLock);
}


static void
answer(int fd, const BString& request)
{
	BString reply;
	BString path;
	int32 sp1 = request.FindFirst(' ');
	int32 sp2 = request.FindFirst(' ', sp1 + 1);
	request.CopyInto(path, sp1 + 1, sp2 - sp1 - 1);

	if (strcmp(sMode, "status12") == 0) {
		reply = "HTTP/1.1 200\r\nContent-Length: 2\r\n\r\nok";
	} else if (strcmp(sMode, "loop401") == 0) {
		reply = "HTTP/1.1 401 Unauthorized\r\n"
			"WWW-Authenticate: Basic realm=\"x\"\r\n"
			"Content-Length: 0\r\n\r\n";
	} else if (strcmp(sMode, "referer") == 0) {
		if (path == "/a") {
			reply = "HTTP/1.1 302 Found\r\nLocation: /b\r\n"
				"Content-Length: 0\r\n\r\n";
		} else
			reply = "HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\nok";
	} else if (strcmp(sMode, "credredirect") == 0
		|| strcmp(sMode, "credsame") == 0) {
		if (path == "/a" && strcmp(sMode, "credsame") == 0) {
			reply = "HTTP/1.1 302 Found\r\nLocation: /b\r\n"
				"Content-Length: 0\r\n\r\n";
		} else if (path == "/a") {
			reply.SetToFormat("HTTP/1.1 302 Found\r\n"
				"Location: http://localhost:%d/b\r\n"
				"Content-Length: 0\r\n\r\n", sPort);
		} else if (request.IFindFirst("\nAuthorization:") < 0) {
			reply = "HTTP/1.1 401 Unauthorized\r\n"
				"WWW-Authenticate: Basic realm=\"other\"\r\n"
				"Content-Length: 0\r\n\r\n";
		} else
			reply = "HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\nok";
	} else if (strcmp(sMode, "chunktrunc") == 0) {
		reply = "HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n"
			"5\r\nhello\r\n";
	} else if (strcmp(sMode, "notmodified") == 0) {
		// 304 has no body, whatever its headers say (RFC 9112 6.3).
		reply = "HTTP/1.1 304 Not Modified\r\n";
		if (path == "/chunked")
			reply << "Transfer-Encoding: chunked\r\n";
		else if (path == "/length")
			reply << "Content-Length: 1234\r\n";
		reply << "\r\n";
	} else if (strcmp(sMode, "bigport") == 0) {
		if (path == "/redirect") {
			reply.SetToFormat("HTTP/1.1 302 Found\r\n"
				"Location: http://127.0.0.1:%d/b\r\n"
				"Content-Length: 0\r\n\r\n", sPort + 65536);
		} else
			reply = "HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\nok";
	} else if (strcmp(sMode, "chunkok") == 0) {
		reply = "HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n"
			"5\r\nhello\r\n6\r\n world\r\n0\r\n\r\n";
	} else if (strcmp(sMode, "bigheader") == 0) {
		// B11: 100 KiB of fields then a body, 400 KiB of fields with no end,
		// or 400 KiB with no line end at all; then the connection closes.
		reply = "HTTP/1.1 200 OK\r\n";
		int lines = path == "/ok" ? 1000 : 4000;
		if (path == "/noeol") {
			reply << "X-Pad: ";
			reply.Append('a', 400 * 1024);
		} else if (path == "/edge") {
			// #1334 review: a header section 100 bytes under 256 KiB, then
			// an 8000-byte body; sent so that the read that ends the header
			// section also holds body bytes past 256 KiB.
			const int32 kSection = 256 * 1024 - 100;
			BString end("Content-Length: 8000\r\n\r\n");
			int32 pad = kSection - reply.Length() - end.Length()
				- (int32)strlen("X-Pad: \r\n");
			reply << "X-Pad: " << BString().Append('a', pad) << "\r\n" << end;
			reply.Append('b', 8000);
			send(fd, reply.String(), 100, 0);
			snooze(100000);
			reply.Remove(0, 100);
		} else {
			for (int i = 0; i < lines; i++)
				reply << "X-Pad-" << i << ": " << BString().Append('a', 90)
					<< "\r\n";
			if (path == "/ok")
				reply << "Content-Length: 2\r\n\r\nok";
		}
	} else if (strcmp(sMode, "geo") == 0) {
		// B33: the geocoding service, by the query's first field.
		if (path.FindFirst("?case=redirect") >= 0)
			reply.SetToFormat("HTTP/1.1 302 Found\r\nLocation: "
				"http://127.0.0.1:%d/countryCode?case=short\r\n"
				"Content-Length: 0\r\n\r\n", sPort);
		else if (path.FindFirst("?case=short") >= 0)
			reply = "HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\nFR";
		else if (path.FindFirst("?case=tiny") >= 0)
			reply = "HTTP/1.1 200 OK\r\nContent-Length: 1\r\n\r\nD";
		else
			reply = "HTTP/1.1 200 OK\r\nContent-Length: 4\r\n\r\nDE\r\n";
	} else if (strcmp(sMode, "tecase") == 0) {
		// B10: codings by path. All bodies are "hello world".
		static const char kGzip[] = "\x1f\x8b\x08\x00\x00\x00\x00\x00\x04\x00"
			"\xcb\x48\xcd\xc9\xc9\x57\x28\xcf\x2f\xca\x49\x01\x00\x85\x11"
			"\x4a\x0d\x0b\x00\x00\x00";
		const char* chunks = "5\r\nhello\r\n6\r\n world\r\n0\r\n\r\n";
		reply = "HTTP/1.1 200 OK\r\n";
		if (path == "/upper")
			reply << "Transfer-Encoding: Chunked\r\n\r\n" << chunks;
		else if (path == "/cl")
			reply << "Transfer-Encoding: chunked\r\nContent-Length: 3\r\n\r\n"
				<< chunks;
		else if (path == "/list")
			reply << "Transfer-Encoding: identity, chunked\r\n\r\n" << chunks;
		else if (path == "/gzupper" || path == "/xgzip") {
			reply << "Content-Encoding: "
				<< (path == "/xgzip" ? "x-gzip" : "GZIP")
				<< "\r\nContent-Length: 31\r\n\r\n";
			for (int i = 0; i < 31; i++)
				reply.Append(kGzip[i], 1);
					// Append(const char*, int32) would stop at the first NUL
		} else
			reply << "Content-Length: 11\r\n\r\nhello world";
	} else if (strcmp(sMode, "notfound") == 0) {
		reply = "HTTP/1.1 404 Not Found\r\nContent-Length: 8\r\n\r\nnotfound";
	} else if (strcmp(sMode, "securecookie") == 0) {
		if (path == "/set") {
			reply = "HTTP/1.1 200 OK\r\n"
				"Set-Cookie: sec=1; Secure; Path=/\r\n"
				"Content-Length: 2\r\n\r\nok";
		} else
			reply = "HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\nok";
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
		if (strcmp(sMode, "gopherfooter") == 0) {
			// B32: a movie item, then another item.
			while (request.FindFirst("\r\n") < 0) {
				ssize_t n = recv(fd, buffer, sizeof(buffer), 0);
				if (n <= 0)
					break;
				request.Append(buffer, n);
			}
			BString menu;
			menu << ";film\t/f.mpg\t127.0.0.1\t" << sPort << "\r\n"
				"0after\t/a.txt\t127.0.0.1\t" << sPort << "\r\n.\r\n";
			send(fd, menu.String(), menu.Length(), 0);
			shutdown(fd, SHUT_RDWR);
			close(fd);
			continue;
		}
		if (strcmp(sMode, "gopherhtml") == 0) {
			// S11: one hostile item per escaping gap.
			while (request.FindFirst("\r\n") < 0) {
				ssize_t n = recv(fd, buffer, sizeof(buffer), 0);
				if (n <= 0)
					break;
				request.Append(buffer, n);
			}
			BString menu;
			menu << "1quote\t/a\" onmouseover=\"alert(1)\t127.0.0.1\t" << sPort
				<< "\r\n"
				"8telnet\tuser\tx\"><img src=x onerror=alert(2)>\t23\r\n"
				"hjs\tURL:javascript:alert(3)\t127.0.0.1\t" << sPort << "\r\n"
				"hweb\tURL:http://example.com/\"><img src=x onerror=alert(4)>"
				"\t127.0.0.1\t" << sPort << "\r\n"
				"hok\tURL:https://example.com/ok\t127.0.0.1\t" << sPort << "\r\n"
				".\r\n";
			send(fd, menu.String(), menu.Length(), 0);
			shutdown(fd, SHUT_RDWR);
			close(fd);
			continue;
		}
		while (request.FindFirst("\r\n\r\n") < 0) {
			ssize_t n = recv(fd, buffer, sizeof(buffer), 0);
			if (n <= 0)
				break;
			request.Append(buffer, n);
		}
		// Read a request body if one was announced.
		int32 cl = request.IFindFirst("\nContent-Length:");
		if (cl >= 0) {
			int32 len = atoi(request.String() + cl + 16);
			int32 have = request.Length() - (request.FindFirst("\r\n\r\n") + 4);
			while (have < len) {
				ssize_t n = recv(fd, buffer, sizeof(buffer), 0);
				if (n <= 0)
					break;
				if (strcmp(sMode, "formescape") == 0)
					request.Append(buffer, n);
				have += n;
			}
		}
		log_request(request);
		answer(fd, request);
		shutdown(fd, SHUT_RDWR);
		close(fd);
	}
}


static void
start_server(const char* mode)
{
	sMode = mode;
	sLogLock = create_sem(1, "log");
	int fd = socket(AF_INET, SOCK_STREAM, 0);
	int one = 1;
	setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &one, sizeof(one));
	sockaddr_in addr;
	memset(&addr, 0, sizeof(addr));
	addr.sin_len = sizeof(addr);
	addr.sin_family = AF_INET;
	addr.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
	addr.sin_port = 0;
	if (bind(fd, (sockaddr*)&addr, sizeof(addr)) != 0 || listen(fd, 8) != 0) {
		perror("server");
		exit(2);
	}
	socklen_t len = sizeof(addr);
	getsockname(fd, (sockaddr*)&addr, &len);
	sPort = ntohs(addr.sin_port);
	resume_thread(spawn_thread(server_thread, "server", B_NORMAL_PRIORITY,
		(void*)(addr_t)fd));

	// "localhost" may be ::1: listen there too, on the same port.
	fd = socket(AF_INET6, SOCK_STREAM, 0);
	sockaddr_in6 addr6;
	memset(&addr6, 0, sizeof(addr6));
	addr6.sin6_len = sizeof(addr6);
	addr6.sin6_family = AF_INET6;
	addr6.sin6_addr = in6addr_loopback;
	addr6.sin6_port = htons(sPort);
	int v6only = 1;
	if (fd >= 0)
		setsockopt(fd, IPPROTO_IPV6, IPV6_V6ONLY, &v6only, sizeof(v6only));
	if (fd < 0 || bind(fd, (sockaddr*)&addr6, sizeof(addr6)) != 0
		|| listen(fd, 8) != 0) {
		printf("(no server on ::1: %s)\n", strerror(errno));
		return;
	}
	resume_thread(spawn_thread(server_thread, "server6", B_NORMAL_PRIORITY,
		(void*)(addr_t)fd));
}


static void
print_log()
{
	acquire_sem(sLogLock);
	printf("server saw %" B_PRId32 " connection(s)\n%s", sConnections,
		sLog.String());
	release_sem(sLogLock);
}


// Runs a request; returns the thread's status, or B_TIMED_OUT (after
// stopping it) when it does not finish within the timeout.
static status_t
run_request(BUrlRequest* request, bigtime_t timeout)
{
	thread_id thread = request->Run();
	bigtime_t end = system_time() + timeout;
	while (request->IsRunning() && system_time() < end)
		snooze(20000);
	if (request->IsRunning()) {
		request->Stop();
		status_t s;
		wait_for_thread(thread, &s);
		return B_TIMED_OUT;
	}
	status_t s;
	wait_for_thread(thread, &s);
	return request->Status();
}


static BString
url_for(const char* path, const char* userInfo = NULL)
{
	BString url("http://");
	if (userInfo != NULL)
		url << userInfo << '@';
	url << "127.0.0.1:" << sPort << path;
	return url;
}


// #pragma mark - BUrl tests


static int
test_urlenc()
{
	BString in("a\xc3\xa9\n");	// "a", U+00E9 in UTF-8, newline
	hexdump("UrlEncode(\"a\\xc3\\xa9\\n\")", BUrl::UrlEncode(in, true, false));
	printf("expected: a%%C3%%A9%%0A\n");

	// Every byte 1-255: the output must be unreserved ASCII or %XX with two
	// upper-case hex digits (RFC 3986 2.1, 2.3), and decode back.
	BString all;
	for (int c = 1; c < 256; c++)
		all << (char)c;
	BString encoded = BUrl::UrlEncode(all, true, false);
	int bad = 0;
	for (int32 i = 0; i < encoded.Length(); i++) {
		char c = encoded[i];
		if (c == '%') {
			if (i + 2 >= encoded.Length() || !isxdigit(encoded[i + 1])
				|| !isxdigit(encoded[i + 2]) || islower(encoded[i + 1])
				|| islower(encoded[i + 2]))
				bad++;
			i += 2;
		} else if (!((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z')
				|| (c >= '0' && c <= '9') || strchr("-._~", c) != NULL))
			bad++;
	}
	BString decoded = BUrl::UrlDecode(encoded, true);
	printf("bytes 1-255: encoded length %" B_PRId32 " (expected 633), %d bad "
		"sequences, decodes back: %s\n", encoded.Length(), bad,
		decoded == all ? "yes" : "no");
	return 0;
}


static int
test_longproto()
{
	for (int len = 100; len <= 300; len += 100) {
		BString s;
		for (int i = 0; i < len; i++)
			s << 'a';
		s << "://example.com/";
		BUrl url(s.String(), false);
		printf("scheme length %d: HasProtocol %d, IsValid %d\n", len,
			url.HasProtocol(), url.IsValid());
	}
	return 0;
}


static int
test_authat()
{
	const char* urls[] = {
		"http://a@b.example@c.example/",
		"http://good.example!evil/",
		"http://h.example:65616/",
		"http://h.example:80abc/",
		"http://h.example:99999999999/",
		NULL
	};
	for (int i = 0; urls[i] != NULL; i++) {
		BUrl url(urls[i], false);
		printf("%s -> user '%s' host '%s' port %d valid %d\n", urls[i],
			url.UserName().String(), url.Host().String(), url.Port(),
			url.IsValid());
	}
	return 0;
}


static int
test_b64()
{
	const char* inputs[] = { "~~~", "u:\xfb\xff", "Aladdin:open sesame",
		NULL };
	for (int i = 0; inputs[i] != NULL; i++) {
		printf("Base64Encode(\"%s\") = %s\n", inputs[i],
			BHttpAuthentication::Base64Encode(inputs[i]).String());
	}
	printf("expected: fn5+ dTr7/w== QWxhZGRpbjpvcGVuIHNlc2FtZQ==\n");
	// > 127 bytes, length % 256 == 1 (257 bytes)
	BString longInput;
	for (int i = 0; i < 257; i++)
		longInput << 'a';
	BString enc = BHttpAuthentication::Base64Encode(longInput);
	int32 firstPad = enc.FindFirst('=');
	printf("257 bytes: encoded length %" B_PRId32 ", first '=' at %" B_PRId32
		" (expected length 344, first '=' at 343)\n", enc.Length(), firstPad);

	// Round trip for lengths 0-299 (bytes 1-255, no NUL: BString)
	int failed = 0;
	int firstFailed = -1;
	for (int length = 0; length < 300; length++) {
		BString input;
		for (int i = 0; i < length; i++)
			input << (char)(1 + (i * 37 + length) % 255);
		BString back = BHttpAuthentication::Base64Decode(
			BHttpAuthentication::Base64Encode(input));
		if (back != input || back.Length() != input.Length()) {
			if (failed++ == 0)
				firstFailed = length;
		}
	}
	printf("round trip, lengths 0-299: %d failed (first: %d)\n", failed,
		firstFailed);
	hexdump("Base64Decode(\"dTr7/w==\")",
		BHttpAuthentication::Base64Decode("dTr7/w=="));
	printf("expected: u:\\xfb\\xff (4 bytes)\n");
	return 0;
}


// #pragma mark - cookie jar tests


static void
list_cookies(BNetworkCookieJar& jar, const char* url)
{
	printf("  cookies for %s:", url);
	BNetworkCookieJar::UrlIterator it = jar.GetUrlIterator(BUrl(url, false));
	const BNetworkCookie* c;
	int n = 0;
	while ((c = it.Next()) != NULL) {
		printf(" %s(secure=%d hostonly=%d validForUrl=%d)",
			c->RawCookie(false).String(), c->Secure(), c->IsHostOnly(),
			c->IsValidForUrl(BUrl(url, false)));
		n++;
	}
	printf("%s\n", n == 0 ? " none" : "");
}


static int
test_cookies()
{
	BNetworkCookieJar jar;
	status_t s;

	s = jar.AddCookie("hostonly=1", BUrl("http://example.com/", false));
	printf("add hostonly=1 from http://example.com/: %s\n", strerror(s));
	s = jar.AddCookie("sec=1; Secure", BUrl("https://example.com/", false));
	printf("add sec=1; Secure from https://example.com/: %s\n", strerror(s));
	s = jar.AddCookie("httpsec=1; Secure", BUrl("http://example.com/", false));
	printf("add httpsec=1; Secure from http://example.com/: %s\n",
		strerror(s));
	s = jar.AddCookie("p=1; Path=/account",
		BUrl("http://example.com/account", false));
	printf("add p=1; Path=/account from http://example.com/account: %s\n",
		strerror(s));

	list_cookies(jar, "http://example.com/");
	list_cookies(jar, "http://sub.example.com/");
	list_cookies(jar, "http://example.com/account");
	list_cookies(jar, "http://example.com/account/x");
	return 0;
}


// The replaced cookie is removed from the list but not deleted: count the
// heap growth over many replacements.
static int
test_cookieleak()
{
	BNetworkCookieJar jar;
	BUrl url("http://example.com/", false);
	for (int round = 0; round < 3; round++) {
		area_info info;
		ssize_t cookie = 0;
		size_t before = 0;
		while (get_next_area_info(B_CURRENT_TEAM, &cookie, &info) == B_OK)
			before += info.ram_size;
		for (int i = 0; i < 20000; i++) {
			BString v;
			v.SetToFormat("c=%d", i);
			jar.AddCookie(v, url);
		}
		cookie = 0;
		size_t after = 0;
		while (get_next_area_info(B_CURRENT_TEAM, &cookie, &info) == B_OK)
			after += info.ram_size;
		printf("round %d: 20000 replacements of one cookie, team RAM +%zu KiB\n",
			round, (after - before) / 1024);
	}
	int n = 0;
	for (BNetworkCookieJar::Iterator it = jar.GetIterator(); it.Next() != NULL;)
		n++;
	printf("cookies in jar: %d\n", n);
	return 0;
}


// #1317 review: a cookie returned by Iterator::NextDomain() must stay valid
// while the iterator exists, even when another thread replaces it. Holds
// the cookie, replaces it from a thread, and reports whether AddCookie()
// finished (and so freed the old cookie) before the iterator went away.
static BNetworkCookieJar* sNdJar;
static BString sNdCookie;
static BUrl sNdUrl;
static int32 sNdDone;

static status_t
nextdomain_replacer(void*)
{
	sNdJar->AddCookie(sNdCookie, sNdUrl);
	atomic_set(&sNdDone, 1);
	return B_OK;
}


static int
test_cookienextdomain()
{
	BNetworkCookieJar jar;
	sNdJar = &jar;
	jar.AddCookie("a=old", BUrl("http://a.example/", false));
	jar.AddCookie("b=old", BUrl("http://b.example/", false));
	thread_id thread;
	{
		BNetworkCookieJar::Iterator it = jar.GetIterator();
		const BNetworkCookie* c = it.NextDomain();
		BString name = c->Name();
		sNdCookie.SetToFormat("%s=new", name.String());
		sNdUrl.SetUrlString(BString("http://") << c->Domain() << "/", false);
		thread = spawn_thread(nextdomain_replacer, "replacer",
			B_NORMAL_PRIORITY, NULL);
		resume_thread(thread);
		snooze(300000);
		printf("AddCookie replacing the held cookie finished while the "
			"iterator held it: %s\n", atomic_get(&sNdDone) ? "yes" : "no (waits)");
		printf("held cookie still reads: %s=%s\n", c->Name().String(),
			c->Value().String());
	}
	status_t r;
	wait_for_thread(thread, &r);
	int n = 0;
	BString values;
	for (BNetworkCookieJar::Iterator it = jar.GetIterator();
			const BNetworkCookie* c = it.Next();) {
		n++;
		values << " " << c->Name() << "=" << c->Value();
	}
	printf("after the iterator: replacer done %d, %d cookies:%s\n",
		(int)atomic_get(&sNdDone), n, values.String());
	return 0;
}


static size_t
team_ram()
{
	area_info info;
	ssize_t cookie = 0;
	size_t total = 0;
	while (get_next_area_info(B_CURRENT_TEAM, &cookie, &info) == B_OK)
		total += info.ram_size;
	return total;
}


// B12: a URL with an empty path (http://example.com, no slash).
static int
test_cookieemptypath()
{
	BNetworkCookieJar jar;
	jar.AddCookie("root=1; Path=/", BUrl("http://example.com/", false));
	BUrl url("http://example.com", false);
	printf("path of http://example.com: '%s'\n", url.Path().String());
	int n = 0;
	const BNetworkCookie* c;
	for (BNetworkCookieJar::UrlIterator it = jar.GetUrlIterator(url);
			(c = it.Next()) != NULL;) {
		printf("  cookie %s\n", c->RawCookie(false).String());
		n++;
	}
	printf("cookies for http://example.com: %d\n", n);
	// Direct calls (the jar's iterator turns an empty path into "/" itself).
	BNetworkCookie cookie("root=1; Path=/", BUrl("http://example.com/", false));
	printf("IsValidForUrl(http://example.com): %d, IsValidForPath(\"\"): %d,"
		" IsValidForPath(\"/\"): %d\n", cookie.IsValidForUrl(url),
		cookie.IsValidForPath(""), cookie.IsValidForPath("/"));
	return 0;
}


// B13: BNetworkCookieJar::operator= dropped the old cookie lists.
static int
test_cookieassign()
{
	BNetworkCookieJar source;
	for (int i = 0; i < 50; i++) {
		BString host, value;
		host.SetToFormat("http://host%d.example.com/", i);
		value.SetToFormat("c%d=%d", i, i);
		source.AddCookie(value, BUrl(host, false));
	}
	BNetworkCookieJar target;
	for (int round = 0; round < 3; round++) {
		size_t before = team_ram();
		for (int i = 0; i < 2000; i++)
			target = source;
		size_t after = team_ram();
		printf("round %d: 2000 assignments of a 50-domain jar, team RAM "
			"+%zu KiB\n", round, (after - before) / 1024);
	}
	int n = 0;
	for (BNetworkCookieJar::Iterator it = target.GetIterator();
			it.Next() != NULL;)
		n++;
	printf("cookies in assigned jar: %d\n", n);
	BNetworkCookieJar copy(target);
	n = 0;
	for (BNetworkCookieJar::Iterator it = copy.GetIterator(); it.Next() != NULL;)
		n++;
	printf("cookies in copied jar: %d\n", n);
	return 0;
}


// #pragma mark - HTTP tests


// Records every UploadProgress() call (B8).
class UploadListener : public BUrlProtocolListener {
public:
	virtual void UploadProgress(BUrlRequest*, off_t bytesSent,
		off_t bytesTotal)
	{
		fCalls << " " << bytesSent << "/" << bytesTotal;
	}

	BString fCalls;
};
static UploadListener sUploadListener;


class DebugListener : public BUrlProtocolListener {
public:
	virtual void DebugMessage(BUrlRequest*, BUrlProtocolDebugMessage type,
		const char* text)
	{
		printf("  [debug %d] %s\n", (int)type, text);
	}
};
static DebugListener sDebugListener;
static BUrlProtocolListener* debug_listener()
{
	return getenv("SKDEBUG") != NULL ? &sDebugListener : NULL;
}


static int
test_status12()
{
	start_server("status12");
	BMallocIO output;
	BUrlRequest* request = BUrlProtocolRoster::MakeRequest(
		BUrl(url_for("/").String(), false), &output);
	status_t s = run_request(request, 10000000);
	const BHttpResult& result
		= dynamic_cast<const BHttpResult&>(request->Result());
	printf("request: %s, status %" B_PRId32 "\n", strerror(s),
		result.StatusCode());
	hexdump("status text", result.StatusText());
	delete request;
	return 0;
}


static int
test_loop401()
{
	start_server("loop401");
	BMallocIO output;
	BUrlContext* context = new BUrlContext();
	BUrlRequest* request = BUrlProtocolRoster::MakeRequest(
		BUrl(url_for("/").String(), false), &output, debug_listener(), context);
	BHttpRequest* http = dynamic_cast<BHttpRequest*>(request);
	http->SetUserName("u");
	http->SetPassword("wrong");
	status_t s = run_request(request, 5000000);
	printf("request after 5 s: %s, status %" B_PRId32 "; server saw %" B_PRId32
		" requests\n", strerror(s),
		dynamic_cast<const BHttpResult&>(request->Result()).StatusCode(),
		sConnections);
	delete request;
	return 0;
}


static int
test_referer()
{
	start_server("referer");
	BMallocIO output;
	BString url = url_for("/a#frag", "user:secret");
	BUrlRequest* request = BUrlProtocolRoster::MakeRequest(
		BUrl(url.String(), false), &output);
	status_t s = run_request(request, 10000000);
	printf("request %s: %s\n", url.String(), strerror(s));
	print_log();
	delete request;
	return 0;
}


static int
test_credredirect()
{
	start_server("credredirect");
	BMallocIO output;
	BUrlContext* context = new BUrlContext();
	BUrlRequest* request = BUrlProtocolRoster::MakeRequest(
		BUrl(url_for("/a").String(), false), &output, debug_listener(),
		context);
	BHttpRequest* http = dynamic_cast<BHttpRequest*>(request);
	http->SetUserName("origuser");
	http->SetPassword("origpass");
	status_t s = run_request(request, 10000000);
	printf("request to 127.0.0.1 with credentials, redirected to localhost: "
		"%s\n", strerror(s));
	print_log();
	printf("(Basic b3JpZ3VzZXI6b3JpZ3Bhc3M= is origuser:origpass)\n");
	delete request;
	return 0;
}


// S6: context authentications are for one scheme, host and port.
static int
test_authscope()
{
	start_server("authscope");
	BUrlContext* context = new BUrlContext();
	struct {
		const char* storedFor;
		int portOffset;
		const char* user;
		const char* path;
	} steps[] = {
		{ "https", 0, "user1", "/a" },	// https, same host and port
		{ "http", 1, "user2", "/b" },	// http, same host, other port
		{ "http", 0, "user3", "/c" },	// http, same host and port
	};
	for (int i = 0; i < 3; i++) {
		BString stored;
		// Stored for the path that is requested, as HttpRequest does after a
		// 401 (the lookup cuts "/a" to "" and never tries "/").
		stored.SetToFormat("%s://127.0.0.1:%d%s", steps[i].storedFor,
			sPort + steps[i].portOffset, steps[i].path);
		BHttpAuthentication auth(steps[i].user, "pass");
		auth.SetMethod(B_HTTP_AUTHENTICATION_BASIC);
		context->AddAuthentication(BUrl(stored.String(), false), auth);
		BMallocIO output;
		BUrlRequest* request = BUrlProtocolRoster::MakeRequest(
			BUrl(url_for(steps[i].path).String(), false), &output, NULL,
			context);
		status_t s = run_request(request, 10000000);
		printf("stored %s for %s, request http://127.0.0.1:PORT%s: %s\n",
			steps[i].user, stored.String(), steps[i].path, strerror(s));
		delete request;
	}
	print_log();
	printf("(dXNlcjE6cGFzcw== is user1:pass, dXNlcjI6cGFzcw== user2:pass, "
		"dXNlcjM6cGFzcw== user3:pass)\n");
	return 0;
}


// B11: response header sections of about 100 KiB (fine), and 400 KiB of
// fields or of one unended line (stopped at 256 KiB with the fix).
static int
test_bigheader()
{
	start_server("bigheader");
	const char* paths[] = { "/ok", "/edge", "/many", "/noeol", NULL };
	for (int i = 0; paths[i] != NULL; i++) {
		BMallocIO output;
		BUrlRequest* request = BUrlProtocolRoster::MakeRequest(
			BUrl(url_for(paths[i]).String(), false), &output);
		status_t s = run_request(request, 20000000);
		const BHttpResult& result
			= dynamic_cast<const BHttpResult&>(request->Result());
		printf("%-7s request %s, status %" B_PRId32 ", %" B_PRId32 " fields, "
			"%zu body bytes\n", paths[i], strerror(s), result.StatusCode(),
			result.Headers().CountHeaders(), output.BufferLength());
		delete request;
	}
	return 0;
}


// B31: a cookie's expiration date as time_t, outside UTC, and after the
// save/load round trip the cookie jar does (ExpirationDate() then
// SetExpirationDate()).
static int
test_cookieexpiry()
{
	setenv("TZ", "EST5EDT", 1);
	tzset();
	time_t probe = 1893456000;
	struct tm local;
	localtime_r(&probe, &local);
	printf("TZ=EST5EDT: 2030-01-01 00:00 UTC is %02d:%02d local\n",
		local.tm_hour, local.tm_min);
	BUrl url("http://example.com/", false);
	BNetworkCookie cookie("a=1; Expires=Tue, 01 Jan 2030 00:00:00 GMT", url);
	printf("Expires=Tue, 01 Jan 2030 00:00:00 GMT: ExpirationDate %" B_PRId64
		" (expected 1893456000)\n", (int64)cookie.ExpirationDate());
	for (int i = 1; i <= 3; i++) {
		cookie.SetExpirationDate(cookie.ExpirationDate());
		printf("after save/load %d: %" B_PRId64 "\n", i,
			(int64)cookie.ExpirationDate());
	}
	return 0;
}


// B33: BGeolocation::Country() against a local geocoding service: a normal
// reply, a 1-byte reply, no server, and a redirect (the last one deadlocked:
// ConnectionOpened locked the listener's mutex twice).
static int
test_geocountry()
{
	start_server("geo");
	const char* cases[] = { "normal", "tiny", "refused", "redirect", NULL };
	for (int i = 0; cases[i] != NULL; i++) {
		BString geocoding;
		geocoding.SetToFormat("http://127.0.0.1:%d/?case=%s",
			strcmp(cases[i], "refused") == 0 ? 1 : sPort, cases[i]);
		BGeolocation geolocation(BUrl("http://127.0.0.1:1/", false),
			BUrl(geocoding.String(), false));
		printf("%-8s: ", cases[i]);
		fflush(stdout);
		BCountry country;
		bigtime_t start = system_time();
		status_t s = geolocation.Country(48.8f, 2.3f, country);
		printf("%s, code \"%s\", %" B_PRIdBIGTIME " ms\n", strerror(s),
			s == B_OK ? country.Code() : "", (system_time() - start) / 1000);
		fflush(stdout);
	}
	return 0;
}


// B30: the legacy BHttpTime output formats, an asctime date, and an
// out-of-range format.
static int
test_httptime()
{
	BDateTime date(BDate(1994, 11, 6), BTime(8, 49, 37));
	const struct { int8 format; const char* name; } formats[] = {
		{ B_HTTP_TIME_FORMAT_RFC1123, "RFC1123" },
		{ B_HTTP_TIME_FORMAT_COOKIE, "COOKIE" },
		{ B_HTTP_TIME_FORMAT_RFC1036, "RFC1036" },
		{ B_HTTP_TIME_FORMAT_ASCTIME, "ASCTIME" },
		{ B_HTTP_TIME_FORMAT_PARSED, "PARSED (from a date)" },
		{ 100, "100 (out of range)" },
	};
	for (size_t i = 0; i < sizeof(formats) / sizeof(formats[0]); i++) {
		BHttpTime time(date);
		printf("ToString(%s): \"%s\"\n", formats[i].name,
			time.ToString(formats[i].format).String());
	}
	const char* inputs[] = {
		"Sun, 06 Nov 1994 08:49:37 GMT",
		"Sunday, 06-Nov-94 08:49:37 GMT",
		"Sun Nov  6 08:49:37 1994",
		NULL
	};
	for (int i = 0; inputs[i] != NULL; i++) {
		BHttpTime time(inputs[i]);
		BDateTime parsed = time.Parse();
		time.SetDate(parsed);
			// Parse() returns the date; ToString() formats the stored one
		printf("Parse(\"%s\"): %04d-%02d-%02d %02d:%02d:%02d, as parsed: "
			"\"%s\"\n", inputs[i], parsed.Date().Year(), parsed.Date().Month(),
			parsed.Date().Day(), parsed.Time().Hour(), parsed.Time().Minute(),
			parsed.Time().Second(), time.ToString().String());
	}
	return 0;
}


// B40: an authentication stored for a directory ("/dir/") or the root ("/")
// is to be used for the paths below it; one stored for "/dir" (no slash)
// was found for "/dir/x" before, and still is.
static int
test_authdir()
{
	start_server("authscope");
	struct {
		const char* user;
		const char* storedFor;
		const char* path;
	} steps[] = {
		{ "user4", "/dir/", "/dir/x" },
		{ "user5", "/", "/y" },
		{ "user6", "/dir", "/dir/z" },
	};
	for (int i = 0; i < 3; i++) {
		BUrlContext* context = new BUrlContext();
		BHttpAuthentication auth(steps[i].user, "pass");
		auth.SetMethod(B_HTTP_AUTHENTICATION_BASIC);
		context->AddAuthentication(BUrl(url_for(steps[i].storedFor).String(),
			false), auth);
		BMallocIO output;
		BUrlRequest* request = BUrlProtocolRoster::MakeRequest(
			BUrl(url_for(steps[i].path).String(), false), &output, NULL,
			context);
		status_t s = run_request(request, 10000000);
		printf("stored %s for %s, request %s: %s\n", steps[i].user,
			steps[i].storedFor, steps[i].path, strerror(s));
		delete request;
	}
	print_log();
	printf("(dXNlcjQ6cGFzcw== is user4:pass, dXNlcjU6cGFzcw== user5:pass, "
		"dXNlcjY6cGFzcw== user6:pass)\n");
	return 0;
}


// S7: a certificate exception accepted for one host, then the same
// certificate from another host name. Needs an https server on 127.0.0.1
// with a self-signed certificate (certscope.sh runs openssl s_server).
class CertListener : public BUrlProtocolListener {
public:
	CertListener(bool accept) : fAccept(accept), fAsked(0) {}
	virtual bool CertificateVerificationFailed(BUrlRequest*, BCertificate&,
		const char* message)
	{
		fAsked++;
		printf("  asked about the certificate (%s): %s\n", message,
			fAccept ? "accept" : "refuse");
		return fAccept;
	}
	bool fAccept;
	int fAsked;
};


static int
test_certscope(int port)
{
	BUrlContext* context = new BUrlContext();
	const char* hosts[] = { "127.0.0.1", "localhost" };
	for (int i = 0; i < 2; i++) {
		CertListener listener(i == 0);
		BString url;
		url.SetToFormat("https://%s:%d/", hosts[i], port);
		BMallocIO output;
		BUrlRequest* request = BUrlProtocolRoster::MakeRequest(
			BUrl(url.String(), false), &output, &listener, context);
		status_t s = run_request(request, 10000000);
		int32 status = dynamic_cast<const BHttpResult&>(request->Result())
			.StatusCode();
		printf("%s: %s, status %" B_PRId32 ", asked %d time(s)\n",
			url.String(), strerror(s), status, listener.fAsked);
		delete request;
	}
	return 0;
}


// #1459 review: a redirect that changes only the port, or only the scheme.
// The first origin answers 401, then (with credentials) 302 to the same host
// and path on the second origin, which asks for credentials too.
// https and http share one port here: a TLS connection starts with 0x16.
static int sOriginPorts[2];
static SSL_CTX* sTls;


static status_t
origin_server(void* data)
{
	int index = (int)(addr_t)data & 1;
	int listenFd = (int)(addr_t)data >> 1;
	while (true) {
		int fd = accept(listenFd, NULL, NULL);
		if (fd < 0)
			return B_OK;
		unsigned char first = 0;
		recv(fd, &first, 1, MSG_PEEK);
		SSL* ssl = NULL;
		if (first == 0x16 && sTls != NULL) {
			ssl = SSL_new(sTls);
			SSL_set_fd(ssl, fd);
			if (SSL_accept(ssl) != 1) {
				// the client checks the certificate during the handshake
				printf("  (TLS handshake not completed)\n");
				SSL_free(ssl);
				close(fd);
				continue;
			}
		}
		atomic_add(&sConnections, 1);
		BString request;
		char buffer[4096];
		while (request.FindFirst("\r\n\r\n") < 0) {
			int n = ssl != NULL ? SSL_read(ssl, buffer, sizeof(buffer))
				: recv(fd, buffer, sizeof(buffer), 0);
			if (n <= 0)
				break;
			request.Append(buffer, n);
		}

		bool scheme = strcmp(sMode, "credscheme") == 0;
		bool firstOrigin = scheme ? ssl != NULL : index == 0;
		bool authorized = request.IFindFirst("\nAuthorization:") >= 0;
		BString logged;
		logged << (ssl != NULL ? "https" : "http") << " port "
			<< (index == 0 ? "A" : "B") << (authorized
				? ", WITH Authorization\n" : ", no Authorization\n") << request;
		log_request(logged);

		BString reply;
		if (!authorized) {
			reply = "HTTP/1.1 401 Unauthorized\r\n"
				"WWW-Authenticate: Basic realm=\"x\"\r\n"
				"Content-Length: 0\r\n\r\n";
		} else if (firstOrigin) {
			reply.SetToFormat("HTTP/1.1 302 Found\r\n"
				"Location: http://127.0.0.1:%d/a\r\n"
				"Content-Length: 0\r\n\r\n", sOriginPorts[scheme ? 0 : 1]);
		} else
			reply = "HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\nok";
		if (ssl != NULL) {
			SSL_write(ssl, reply.String(), reply.Length());
			SSL_shutdown(ssl);
			SSL_free(ssl);
		} else
			send(fd, reply.String(), reply.Length(), 0);
		shutdown(fd, SHUT_RDWR);
		close(fd);
	}
}


static int
test_credorigin(const char* mode, const char* pem)
{
	sMode = mode;
	sLogLock = create_sem(1, "log");
	bool scheme = strcmp(mode, "credscheme") == 0;
	if (scheme) {
		SSL_library_init();
		sTls = SSL_CTX_new(SSLv23_server_method());
		if (sTls == NULL || pem == NULL
			|| SSL_CTX_use_certificate_file(sTls, pem, SSL_FILETYPE_PEM) != 1
			|| SSL_CTX_use_PrivateKey_file(sTls, pem, SSL_FILETYPE_PEM) != 1) {
			printf("no certificate\n");
			return 2;
		}
	}
	for (int i = 0; i < 2; i++) {
		int fd = socket(AF_INET, SOCK_STREAM, 0);
		sockaddr_in addr;
		memset(&addr, 0, sizeof(addr));
		addr.sin_len = sizeof(addr);
		addr.sin_family = AF_INET;
		addr.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
		if (bind(fd, (sockaddr*)&addr, sizeof(addr)) != 0
			|| listen(fd, 8) != 0) {
			perror("server");
			return 2;
		}
		socklen_t len = sizeof(addr);
		getsockname(fd, (sockaddr*)&addr, &len);
		sOriginPorts[i] = ntohs(addr.sin_port);
		resume_thread(spawn_thread(origin_server, "origin server",
			B_NORMAL_PRIORITY, (void*)(addr_t)(fd * 2 + i)));
	}

	BString url;
	url.SetToFormat("%s://127.0.0.1:%d/a", scheme ? "https" : "http",
		sOriginPorts[0]);
	BMallocIO output;
	CertListener listener(true);
	BUrlContext* context = new BUrlContext();
	BUrlRequest* request = BUrlProtocolRoster::MakeRequest(
		BUrl(url.String(), false), &output, &listener, context);
	BHttpRequest* http = dynamic_cast<BHttpRequest*>(request);
	http->SetUserName("origuser");
	http->SetPassword("origpass");
	status_t s = run_request(request, 10000000);
	printf("%s: %s, status %d (expected 401: 3 requests, the last one "
		"without Authorization)\n", mode, strerror(s),
		(int)dynamic_cast<const BHttpResult&>(request->Result()).StatusCode());
	print_log();
	delete request;
	return 0;
}


// S15: multipart part headers from a hostile field name, file name and
// BEOS:TYPE (200 bytes; stock reads it into a 128-byte buffer).
static int
test_formescape()
{
	start_server("formescape");
	create_directory("/tmp/skform", 0755);
	BPath path("/tmp/skform", "q\"x\r\nX-File-Injected: 1.txt");
	BFile file(path.Path(), B_CREATE_FILE | B_ERASE_FILE | B_WRITE_ONLY);
	file.Write("hi\n", 3);
	BString type("text/");
	for (int i = 0; i < 200; i++)
		type << 'a';
	file.WriteAttr("BEOS:TYPE", B_MIME_STRING_TYPE, 0, type.String(),
		type.Length() + 1);
	file.Unset();

	BHttpForm form;
	form.AddString("n\"\r\nX-Name-Injected: 1", "v");
	form.AddFile("f", path);
	form.SetFormType(B_HTTP_FORM_MULTIPART);
	// A listener: without one, the upload loop calls
	// fListener->UploadProgress() on NULL (B8, fixed separately).
	BUrlProtocolListener listener;
	BMallocIO output;
	BUrlRequest* request = BUrlProtocolRoster::MakeRequest(
		BUrl(url_for("/up").String(), false), &output, &listener);
	dynamic_cast<BHttpRequest*>(request)->SetPostFields(form);
	status_t s = run_request(request, 10000000);
	printf("multipart with hostile names and a 205-byte type: %s\n",
		strerror(s));
	BStringList lines;
	sLog.Split("\r\n", false, lines);
	for (int32 i = 0; i < lines.CountStrings(); i++) {
		const BString& line = lines.StringAt(i);
		if (line.StartsWith("Content-Type: multipart") || line.StartsWith("--")
			|| line.StartsWith("Content-Disposition") || line.StartsWith("X-")
			|| (line.StartsWith("Content-Type") && line.Length() < 60))
			printf("  %s\n", line.String());
		else if (line.StartsWith("Content-Type"))
			printf("  %.40s... (%" B_PRId32 " bytes)\n", line.String(),
				line.Length());
	}
	delete request;
	return 0;
}


// S16: a path with CRLF set with BUrl::SetPath().
static int
test_urlsplit()
{
	start_server("urlsplit");
	BUrl url(url_for("/a").String(), false);
	url.SetPath("/a HTTP/1.1\r\nX-Injected: yes\r\nX-Pad: /a");
	BMallocIO output;
	BUrlRequest* request = BUrlProtocolRoster::MakeRequest(url, &output, NULL);
	status_t s = run_request(request, 10000000);
	printf("path with CRLF set with SetPath(): %s\n", strerror(s));
	print_log();
	delete request;

	// #1329 review: through a proxy the scheme goes into the request line.
	// The test server is the proxy.
	sLog = "";
	BUrlContext* context = new BUrlContext();
	context->AcquireReference();
	context->SetProxy("127.0.0.1", sPort);
	BUrl good(url_for("/a").String(), false);
	request = BUrlProtocolRoster::MakeRequest(good, &output, NULL, context);
	BUrl bad(good);
	bad.SetProtocol("http\r\nX-Injected: yes\r\nX-Pad: http");
	request->SetUrl(bad);
	s = run_request(request, 10000000);
	printf("scheme with CRLF through a proxy: %s\n", strerror(s));
	print_log();
	delete request;
	context->ReleaseReference();
	return 0;
}


// S11: the HTML BGopherRequest makes of a hostile gopher menu.
static int
test_gopherhtml()
{
	start_server("gopherhtml");
	BString url;
	url.SetToFormat("gopher://127.0.0.1:%d/1/%%3Cb%%3Ex", sPort);
		// BUrl rejects a raw "<" (not valid in a URL)
	BMallocIO output;
	BUrlRequest* request = BUrlProtocolRoster::MakeRequest(
		BUrl(url.String(), false), &output, NULL);
	if (request == NULL) {
		printf("no gopher request\n");
		return 1;
	}
	status_t s = run_request(request, 10000000);
	printf("gopher request: %s, %" B_PRIuSIZE " bytes of HTML\n", strerror(s),
		output.BufferLength());
	BString html((const char*)output.Buffer(), output.BufferLength());
	BStringList lines;
	html.Split("\n", false, lines);
	for (int32 i = 0; i < lines.CountStrings(); i++) {
		const BString& line = lines.StringAt(i);
		if (line.FindFirst("<a href=\"gopher") >= 0 || line.FindFirst("<a href=\"telnet") >= 0
			|| line.FindFirst("<a href=\"http") >= 0 || line.FindFirst("<a href=\"java") >= 0
			|| line.FindFirst("<title>") >= 0)
			printf("  %s\n", line.String());
	}
	delete request;
	return 0;
}


// S3: a redirect to the same origin keeps the credentials.
static int
test_credsame()
{
	start_server("credsame");
	BMallocIO output;
	BUrlContext* context = new BUrlContext();
	BUrlRequest* request = BUrlProtocolRoster::MakeRequest(
		BUrl(url_for("/a").String(), false), &output, debug_listener(),
		context);
	BHttpRequest* http = dynamic_cast<BHttpRequest*>(request);
	http->SetUserName("origuser");
	http->SetPassword("origpass");
	status_t s = run_request(request, 10000000);
	printf("request with credentials, redirected to /b on the same host: "
		"%s, status %d\n", strerror(s),
		(int)dynamic_cast<const BHttpResult&>(request->Result()).StatusCode());
	print_log();
	delete request;
	return 0;
}


static int
test_chunktrunc()
{
	start_server("chunktrunc");
	BMallocIO output;
	BUrlRequest* request = BUrlProtocolRoster::MakeRequest(
		BUrl(url_for("/").String(), false), &output);
	status_t s = run_request(request, 10000000);
	printf("chunked response without the last chunk: request %s, "
		"%zu bytes delivered\n", strerror(s), output.BufferLength());
	delete request;
	return 0;
}


// B32: the end of a Gopher menu page: the footer without a listener, the
// movie item's closing tag, and a listener with no output (crashed).
static int
test_gopherfooter()
{
	start_server("gopherfooter");
	BString url;
	url.SetToFormat("gopher://127.0.0.1:%d/1/", sPort);
	BMallocIO output;
	BUrlRequest* request = BUrlProtocolRoster::MakeRequest(
		BUrl(url.String(), false), &output, NULL);
	status_t s = run_request(request, 10000000);
	BString html((const char*)output.Buffer(), output.BufferLength());
	BString tail;
	html.CopyInto(tail, html.FindFirst("film"), html.Length());
	printf("no listener: %s, ends with </html>: %d, </video>: %d, "
		"</audio>: %d\n", strerror(s), html.EndsWith("</html>\n"),
		html.FindFirst("</video>") >= 0, html.FindFirst("</audio>") >= 0);
	hexdump("  from the movie item", tail);
	delete request;

	printf("listener, no output: ");
	fflush(stdout);
	BUrlProtocolListener listener;
	request = BUrlProtocolRoster::MakeRequest(BUrl(url.String(), false),
		NULL, &listener);
	s = run_request(request, 10000000);
	printf("%s (no crash)\n", strerror(s));
	delete request;
	return 0;
}


// B29: BHttpForm parsing a form string past 32767 bytes.
static int
test_formparse()
{
	int lengths[] = { 10, 32000, 40000, 70000, 0 };
	for (int i = 0; lengths[i] != 0; i++) {
		BString name;
		for (int j = 0; j < lengths[i]; j++)
			name << 'x';
		BString formString;
		formString << "a=1&" << name << "=v&b=2";
		BHttpForm form(formString);
		printf("long name %6d: a %d, long %d, b %d, raw data %" B_PRId32
			" bytes (input %" B_PRId32 ")\n", lengths[i], form.HasField("a"),
			form.HasField(name), form.HasField("b"), form.RawData().Length(),
			formString.Length());
		fflush(stdout);
	}
	return 0;
}


// B7: Digest authorization, from the RFC 2617 section 3.5 challenge. The
// expected response is computed here from the cnonce and nc that were sent.
static BString
md5_hex(const BString& s)
{
	unsigned char digest[16];
	MD5((const unsigned char*)s.String(), s.Length(), digest);
	BString hex;
	for (int i = 0; i < 16; i++)
		hex << "0123456789abcdef"[digest[i] >> 4]
			<< "0123456789abcdef"[digest[i] & 0xf];
	return hex;
}


static BString
digest_param(const BString& header, const char* name)
{
	BString key;
	key << " " << name << "=";
	int32 start = header.FindFirst(key);
	if (start < 0)
		return BString("(none)");
	start += key.Length();
	bool quoted = header[start] == '"';
	if (quoted)
		start++;
	int32 end = header.FindFirst(quoted ? "\"" : ",", start);
	if (end < 0)
		end = header.Length();
	BString value;
	header.CopyInto(value, start, end - start);
	return value;
}


static void
digest_check(BHttpAuthentication& auth, const char* url)
{
	BString header = auth.Authorization(BUrl(url, false), "GET");
	BString uri = digest_param(header, "uri");
	BString qop = digest_param(header, "qop");
	BString nonce = digest_param(header, "nonce");
	BString ha1 = md5_hex("Mufasa:testrealm@host.com:Circle Of Life");
	BString ha2 = md5_hex(BString("GET:") << uri);
	BString expected;
	if (qop == "(none)")
		expected = md5_hex(BString(ha1) << ":" << nonce << ":" << ha2);
	else {
		expected = md5_hex(BString(ha1) << ":" << nonce << ":"
			<< digest_param(header, "nc") << ":"
			<< digest_param(header, "cnonce") << ":auth:" << ha2);
	}
	printf("%s\n  uri %s, qop %s, cnonce %s, nc %s, response %s\n", url,
		uri.String(), qop.String(), digest_param(header, "cnonce").String(),
		digest_param(header, "nc").String(),
		digest_param(header, "response") == expected ? "ok" : "WRONG");
}


static int
test_digest()
{
	const char* challenge = "Digest realm=\"testrealm@host.com\", qop=\"auth\", "
		"nonce=\"dcd98b7102dd2f0e8b11d0f600bfb0c093\", "
		"opaque=\"5ccc069c403ebaf9f0171e9517f40e41\"";
	BHttpAuthentication auth("Mufasa", "Circle Of Life");
	printf("with qop:\n");
	auth.Initialize(challenge);
	digest_check(auth, "http://www.nowhere.org/dir/index.html");
	digest_check(auth, "http://www.nowhere.org/dir/index.html?a=b");
	printf("same challenge again (a new 401):\n");
	auth.Initialize(challenge);
	digest_check(auth, "http://www.nowhere.org/dir/index.html");
	printf("without qop (RFC 2069 form):\n");
	auth.Initialize("Digest realm=\"testrealm@host.com\", "
		"nonce=\"dcd98b7102dd2f0e8b11d0f600bfb0c093\"");
	digest_check(auth, "http://www.nowhere.org/dir/index.html");
	digest_check(auth, "http://www.nowhere.org");
	return 0;
}


// B16: the cases of the in-tree DataTest (src/tests/kits/net/service), its
// disabled SimpleTest and UrlDecodeTest included, plus a few more: a
// percent-encoded base64 padding and a %00 byte.
static int
test_datatest()
{
	struct { const char* url; const char* expected; size_t length; } tests[] = {
		{ "data:,A%20brief%20note", "A brief note", 12 },	// SimpleTest
		{ "data:text/plain;charset=iso-8859-7,%b8%f7%fe", "\xb8\xf7\xfe", 3 },
		{ "data:", "", 0 },								// EmptyTest
		{ "data:,", "", 0 },
		{ "data:text/plain,", "", 0 },
		{ "data:;base64,", "", 0 },
		{ "data:test", "test", 4 },						// InvalidTest
		{ "data:,;test", ";test", 5 },
		{ "data:;,test", "test", 4 },
		{ "data:,a,b", "a,b", 3 },
		{ "data:;base64,hello", "", 0 },
		{ "data:text/html;base64,VGhpcyBpcyBhIHRlc3QK", "This is a test\n", 15 },
		{ "data:text/plain,test", "test", 4 },			// CharsetTest
		{ "data:;charset=UTF-8,Hello", "Hello", 5 },
		{ "data:%20", " ", 1 },							// UrlDecodeTest
		{ "data:%2", "%2", 2 },
		{ "data:%", "%", 1 },
		{ "data:%-1", "%-1", 3 },
		{ "data:%202", " 2", 2 },
		{ "data:;base64,SGk%3D", "Hi", 2 },				// new
		{ "data:,a%00b", "a\0b", 3 },
		{ "data:,1+1", "1+1", 3 },
	};
	int failed = 0;
	for (size_t i = 0; i < sizeof(tests) / sizeof(tests[0]); i++) {
		BMallocIO output;
		BUrlRequest* request = BUrlProtocolRoster::MakeRequest(
			BUrl(tests[i].url, true), &output);
		if (request == NULL) {
			printf("%-45s no request\n", tests[i].url);
			failed++;
			continue;
		}
		run_request(request, 10000000);
		bool ok = output.BufferLength() == tests[i].length
			&& memcmp(output.Buffer(), tests[i].expected, tests[i].length) == 0;
		if (!ok)
			failed++;
		BString body((const char*)output.Buffer(), output.BufferLength());
		printf("%-45s %s ", tests[i].url, ok ? "ok  " : "FAIL");
		hexdump("got", body);
		delete request;
	}
	printf("%d of %d failed\n", failed, (int)(sizeof(tests) / sizeof(tests[0])));
	return 0;
}


// B10: transfer and content codings in other cases, as lists, and chunked
// with a Content-Length (which is to be ignored, RFC 9112 section 6.3).
// Each should deliver the 11 bytes "hello world".
static int
test_tecase()
{
	start_server("tecase");
	const char* paths[] = { "/plain", "/upper", "/cl", "/list", "/gzupper",
		"/xgzip", NULL };
	for (int i = 0; paths[i] != NULL; i++) {
		BMallocIO output;
		BUrlRequest* request = BUrlProtocolRoster::MakeRequest(
			BUrl(url_for(paths[i]).String(), false), &output);
		status_t s = run_request(request, 10000000);
		BString body((const char*)output.Buffer(), output.BufferLength());
		printf("%-9s request %s, %" B_PRIuSIZE " bytes received, ", paths[i],
			strerror(s), output.BufferLength());
			// (the BString, and so the dump, stops at a NUL byte)
		hexdump("body", body);
		delete request;
	}
	return 0;
}


// A complete chunked response (two chunks and the last chunk): must still
// end with B_OK and all 11 bytes (checks B9 does not break normal use).
static int
test_chunkok()
{
	start_server("chunkok");
	BMallocIO output;
	BUrlRequest* request = BUrlProtocolRoster::MakeRequest(
		BUrl(url_for("/").String(), false), &output);
	status_t s = run_request(request, 10000000);
	printf("complete chunked response: request %s, %zu bytes delivered\n",
		strerror(s), output.BufferLength());
	delete request;
	return 0;
}


// #1342 review: a port above 65535 (65536 + the server's port, which a
// 16-bit cut would turn into the server's port), given directly and as a
// redirect target.
static int
test_bigport()
{
	start_server("bigport");
	BString direct;
	direct.SetToFormat("http://127.0.0.1:%d/a", sPort + 65536);
	const char* urls[] = {direct.String(), NULL};
	BString redirect = url_for("/redirect");
	urls[1] = redirect.String();
	for (int i = 0; i < 2; i++) {
		sConnections = 0;
		BMallocIO output;
		BUrl url(urls[i], false);
		BUrlRequest* request = BUrlProtocolRoster::MakeRequest(url, &output);
		if (request == NULL) {
			printf("%s: no request (IsValid %d)\n", i == 0 ? "direct"
				: "redirect", url.IsValid());
			continue;
		}
		status_t s = run_request(request, 10000000);
		printf("%s: %s, status %d, server saw %d connection(s), %zu bytes\n",
			i == 0 ? "port 65536 + server port" : "redirect to such a port",
			strerror(s), (int)dynamic_cast<const BHttpResult&>(
				request->Result()).StatusCode(), (int)sConnections,
			output.BufferLength());
		delete request;
	}
	return 0;
}


// #1295 review: a 304 has no body even with a chunked Transfer-Encoding or
// a Content-Length; each must end with B_OK, code 304 and no data.
static int
test_notmodified()
{
	start_server("notmodified");
	const char* paths[] = {"/chunked", "/length", "/plain"};
	for (int i = 0; i < 3; i++) {
		BMallocIO output;
		BUrlRequest* request = BUrlProtocolRoster::MakeRequest(
			BUrl(url_for(paths[i]).String(), false), &output);
		status_t s = run_request(request, 10000000);
		printf("304 %s: request %s, status %d, %zu bytes delivered\n",
			paths[i] + 1, strerror(s), (int)dynamic_cast<const BHttpResult&>(
				request->Result()).StatusCode(), output.BufferLength());
		delete request;
	}
	return 0;
}


// B36: a 404 with a body, without SetStopOnError(). The request should
// end with B_RESOURCE_NOT_FOUND, report code 404 and deliver the 8-byte
// body (not B_INTERRUPTED with no body). Before each
// request a freed block of the object's size is filled with 0xff (or 0x00),
// so an uninitialised option bit reads the same way on every build.
static int
test_notfound()
{
	start_server("notfound");
	const int fills[] = {0xff, 0x00};
	for (int f = 0; f < 2; f++) {
		int fill = fills[f];
		int good = 0;
		BString first;
		for (int i = 0; i < 10; i++) {
			void* block = malloc(sizeof(BHttpRequest));
			memset(block, fill, sizeof(BHttpRequest));
			free(block);
			BMallocIO output;
			BUrlRequest* request = BUrlProtocolRoster::MakeRequest(
				BUrl(url_for("/missing").String(), false), &output);
			status_t s = run_request(request, 10000000);
			int32 code = dynamic_cast<const BHttpResult&>(
				request->Result()).StatusCode();
			if (s == B_RESOURCE_NOT_FOUND && code == 404
				&& output.BufferLength() == 8)
				good++;
			if (i == 0) {
				first.SetToFormat("request %s, code %" B_PRId32 ", %zu bytes",
					strerror(s), code, output.BufferLength());
			}
			delete request;
		}
		printf("heap filled with 0x%02x: %d/10 requests got "
			"B_RESOURCE_NOT_FOUND, 404 and the 8-byte body (first: %s)\n",
			fill, good, first.String());
	}
	return 0;
}


static int
test_securecookie()
{
	start_server("securecookie");
	BUrlContext* context = new BUrlContext();
	for (int i = 0; i < 2; i++) {
		BMallocIO output;
		BUrlRequest* request = BUrlProtocolRoster::MakeRequest(
			BUrl(url_for(i == 0 ? "/set" : "/get").String(), false), &output,
			NULL, context);
		status_t s = run_request(request, 10000000);
		printf("request %d: %s\n", i, strerror(s));
		delete request;
	}
	print_log();
	return 0;
}


static int
test_devnull()
{
	BMallocIO output;
	BUrlRequest* request = BUrlProtocolRoster::MakeRequest(
		BUrl("file:///dev/null", false), &output);
	status_t s = run_request(request, 3000000);
	printf("file:///dev/null after 3 s: %s, %zu bytes of output\n",
		strerror(s), output.BufferLength());
	BString head((const char*)output.Buffer(),
		output.BufferLength() < 64 ? output.BufferLength() : 64);
	hexdump("first bytes", head);
	delete request;
	return 0;
}


// B14 regression check: file: URLs that must still work (a regular file, a
// directory listing) and other special nodes. Each runs in its own process
// (sktest fileurl <url>), as an abort would end the whole run.
static int
test_fileurl(const char* url)
{
	BMallocIO output;
	BUrlRequest* request = BUrlProtocolRoster::MakeRequest(BUrl(url, false),
		&output);
	status_t s = run_request(request, 3000000);
	printf("%s: %s, %zu bytes", url, strerror(s), output.BufferLength());
	BString text((const char*)output.Buffer(), output.BufferLength());
	int32 lines = 0;
	for (int32 i = 0; i < text.Length(); i++) {
		if (text[i] == '\n')
			lines++;
	}
	if (text.StartsWith("+/,\t..\r\n"))
		printf(", directory listing of %" B_PRId32 " lines", lines);
	printf("\n");
	delete request;
	return 0;
}


static int
test_upload(bool withListener, int32 size)
{
	start_server("upload");
	const char* path = "/tmp/sktest-upload.txt";
	BFile file(path, B_CREATE_FILE | B_ERASE_FILE | B_WRITE_ONLY);
	for (int32 i = 0; i < size; i++)
		file.Write(&"hello\n"[i % 6], 1);
	file.Unset();

	BHttpForm form;
	form.AddFile("f", BPath(path));
	form.SetFormType(B_HTTP_FORM_MULTIPART);
	BMallocIO output;
	BUrlRequest* request = BUrlProtocolRoster::MakeRequest(
		BUrl(url_for("/up").String(), false), &output,
		withListener ? &sUploadListener : NULL);
	dynamic_cast<BHttpRequest*>(request)->SetPostFields(form);
	status_t s = run_request(request, 10000000);
	printf("multipart file upload of %" B_PRId32 " bytes %s a listener: %s\n",
		size, withListener ? "with" : "without", strerror(s));
	if (withListener)
		printf("UploadProgress calls:%s\n", sUploadListener.fCalls.String());
	delete request;
	return 0;
}


int
main(int argc, char** argv)
{
	if (argc < 2) {
		fprintf(stderr, "usage: %s urlenc|longproto|authat|b64|cookies|"
			"cookieleak|cookienextdomain|cookieassign|cookieemptypath|status12|loop401|referer|credredirect|credsame|credport|credscheme <pem>|authscope|gopherhtml|urlsplit|formescape|certscope <port>|chunktrunc|tecase|datatest|digest|formparse|gopherfooter|authdir|httptime|geocountry|cookieexpiry|bigheader|"
			"chunkok|notmodified|bigport|securecookie|devnull|upload|uploadlistener|uploadbig|"
			"uploadbiglistener|notfound|fileurl <url>\n", argv[0]);
		return 1;
	}
	setvbuf(stdout, NULL, _IOLBF, 0);
	const char* t = argv[1];
	if (!strcmp(t, "urlenc")) return test_urlenc();
	if (!strcmp(t, "longproto")) return test_longproto();
	if (!strcmp(t, "authat")) return test_authat();
	if (!strcmp(t, "b64")) return test_b64();
	if (!strcmp(t, "cookies")) return test_cookies();
	if (!strcmp(t, "cookieleak")) return test_cookieleak();
	if (!strcmp(t, "cookienextdomain")) return test_cookienextdomain();
	if (!strcmp(t, "cookieassign")) return test_cookieassign();
	if (!strcmp(t, "cookieemptypath")) return test_cookieemptypath();
	if (!strcmp(t, "status12")) return test_status12();
	if (!strcmp(t, "loop401")) return test_loop401();
	if (!strcmp(t, "referer")) return test_referer();
	if (!strcmp(t, "credredirect")) return test_credredirect();
	if (!strcmp(t, "credsame")) return test_credsame();
	if (!strcmp(t, "credport")) return test_credorigin("credport", NULL);
	if (!strcmp(t, "credscheme") && argc > 2)
		return test_credorigin("credscheme", argv[2]);
	if (!strcmp(t, "authscope")) return test_authscope();
	if (!strcmp(t, "gopherhtml")) return test_gopherhtml();
	if (!strcmp(t, "urlsplit")) return test_urlsplit();
	if (!strcmp(t, "formescape")) return test_formescape();
	if (!strcmp(t, "certscope") && argc > 2) return test_certscope(atoi(argv[2]));
	if (!strcmp(t, "chunktrunc")) return test_chunktrunc();
	if (!strcmp(t, "securecookie")) return test_securecookie();
	if (!strcmp(t, "devnull")) return test_devnull();
	if (!strcmp(t, "fileurl") && argc > 2) return test_fileurl(argv[2]);
	if (!strcmp(t, "chunkok")) return test_chunkok();
	if (!strcmp(t, "notmodified")) return test_notmodified();
	if (!strcmp(t, "bigport")) return test_bigport();
	if (!strcmp(t, "tecase")) return test_tecase();
	if (!strcmp(t, "datatest")) return test_datatest();
	if (!strcmp(t, "digest")) return test_digest();
	if (!strcmp(t, "formparse")) return test_formparse();
	if (!strcmp(t, "gopherfooter")) return test_gopherfooter();
	if (!strcmp(t, "authdir")) return test_authdir();
	if (!strcmp(t, "httptime")) return test_httptime();
	if (!strcmp(t, "geocountry")) return test_geocountry();
	if (!strcmp(t, "cookieexpiry")) return test_cookieexpiry();
	if (!strcmp(t, "bigheader")) return test_bigheader();
	if (!strcmp(t, "upload")) return test_upload(false, 6);
	if (!strcmp(t, "uploadlistener")) return test_upload(true, 6);
	if (!strcmp(t, "uploadbig")) return test_upload(false, 10000);
	if (!strcmp(t, "uploadbiglistener")) return test_upload(true, 10000);
	if (!strcmp(t, "notfound")) return test_notfound();
	fprintf(stderr, "unknown test %s\n", t);
	return 1;
}
