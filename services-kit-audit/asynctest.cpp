/*
 * S14: BUrlProtocolAsynchronousListener::HostnameResolved() argument.
 * A request to 127.0.0.1:1 resolves (no lookup needed), then fails to
 * connect. Prints the fields of the HOSTNAME_RESOLVED message and the
 * address HostnameResolved() gets, then quits when the request completes.
 * Build: build-async.sh (links the libnetservices objects build.sh made).
 */

#include <stdio.h>
#include <string.h>

#include <Application.h>
#include <DataIO.h>
#include <Message.h>
#include <Url.h>

#include <UrlProtocolAsynchronousListener.h>
#include <UrlProtocolRoster.h>
#include <UrlRequest.h>

using namespace BPrivate::Network;


class Listener : public BUrlProtocolAsynchronousListener {
public:
	Listener()
		:
		BUrlProtocolAsynchronousListener(true)
	{
	}

	virtual void
	MessageReceived(BMessage* message)
	{
		int8 type;
		if (message->FindInt8("be:urlProtocolMessageType", &type) == B_OK
			&& type == B_URL_PROTOCOL_HOSTNAME_RESOLVED) {
			printf("HOSTNAME_RESOLVED message: url:hostIp %s, url:ip %s\n",
				message->HasString("url:hostIp") ? "present" : "absent",
				message->HasString("url:ip") ? "present" : "absent");
		}
		BUrlProtocolAsynchronousListener::MessageReceived(message);
	}

	virtual void
	HostnameResolved(BUrlRequest*, const char* ip)
	{
		// Stock passes an uninitialised pointer: print it before using it.
		printf("HostnameResolved: ip pointer %p\n", ip);
		printf("HostnameResolved: ip '%s'\n", ip);
	}

	virtual void
	RequestCompleted(BUrlRequest*, bool success)
	{
		printf("RequestCompleted: success %d\n", success);
		be_app->PostMessage(B_QUIT_REQUESTED);
	}
};


class App : public BApplication {
public:
	App()
		:
		BApplication("application/x-vnd.ska-asynctest"),
		fRequest(NULL)
	{
	}

	virtual void
	ReadyToRun()
	{
		fListener = new Listener();
		fRequest = BUrlProtocolRoster::MakeRequest(
			BUrl("http://127.0.0.1:1/", false), &fOutput,
			fListener->SynchronousListener());
		if (fRequest == NULL || fRequest->Run() < 0) {
			printf("could not start the request\n");
			PostMessage(B_QUIT_REQUESTED);
		}
	}

	BUrlRequest* fRequest;
	Listener* fListener;
	BMallocIO fOutput;
};


int
main()
{
	setvbuf(stdout, NULL, _IOLBF, 0);
	App app;
	app.Run();
	return 0;
}
