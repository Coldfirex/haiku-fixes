/*
 * Copyright 2026, Alan Shearer.
 * Distributed under the terms of the MIT License.
 *
 * ctlwin <old|new> [node name]: shows the parameter web of a media node
 * (default: the audio mixer) in a window built like CodyCam's "Video
 * settings" window, before (old) or after (new) codycam-settings-window, and
 * prints the window size and how far each scroll bar can scroll.
 */

#include <stdio.h>
#include <string.h>

#include <algorithm>

#include <Application.h>
#include <GroupLayout.h>
#include <MediaRoster.h>
#include <MediaTheme.h>
#include <ParameterWeb.h>
#include <Screen.h>
#include <ScrollBar.h>
#include <ScrollView.h>
#include <TabView.h>
#include <Window.h>


static void
print_scroll(BView* view, int depth)
{
	BScrollView* scrollView = dynamic_cast<BScrollView*>(view);
	if (scrollView != NULL && !scrollView->IsHidden()) {
		float hMax = 0, vMax = 0;
		if (BScrollBar* bar = scrollView->ScrollBar(B_HORIZONTAL))
			bar->GetRange(NULL, &hMax);
		if (BScrollBar* bar = scrollView->ScrollBar(B_VERTICAL))
			bar->GetRange(NULL, &vMax);
		BRect frame = scrollView->Frame();
		printf("  scroll view '%s' %.0fx%.0f: can scroll %.0f px across, "
			"%.0f px down\n", scrollView->Name(), frame.Width() + 1,
			frame.Height() + 1, hMax, vMax);
		return;
	}
	for (int32 i = 0; i < view->CountChildren(); i++)
		print_scroll(view->ChildAt(i), depth + 1);
}


int
main(int argc, char** argv)
{
	bool fixed = argc > 1 && strcmp(argv[1], "new") == 0;
	BApplication app("application/x-vnd.test-ctlwin");

	BMediaRoster* roster = BMediaRoster::Roster();
	media_node node;
	if (roster->GetAudioMixer(&node) != B_OK) {
		fprintf(stderr, "no audio mixer\n");
		return 1;
	}
	BParameterWeb* web = NULL;
	if (roster->GetParameterWebFor(node, &web) != B_OK || web == NULL) {
		fprintf(stderr, "no parameter web\n");
		return 1;
	}
	BView* view = BMediaTheme::ViewFor(web);

	BWindow* window;
	if (!fixed) {
		// as in CodyCam's ControlWindow on main
		window = new BWindow(view->Bounds().OffsetToSelf(100, 100),
			"Video settings (old)", B_TITLED_WINDOW, B_ASYNCHRONOUS_CONTROLS);
		window->AddChild(view);
	} else {
		// as in codycam-settings-window
		window = new BWindow(BRect(100, 100, 500, 400), "Video settings (new)",
			B_TITLED_WINDOW, B_ASYNCHRONOUS_CONTROLS
				| B_AUTO_UPDATE_SIZE_LIMITS);
		window->SetLayout(new BGroupLayout(B_VERTICAL));
		window->AddChild(view);
		BSize size = window->GetLayout()->PreferredSize();
		BRect screen = BScreen(window).Frame();
		window->ResizeTo(std::min(size.width, screen.Width() * 0.9f),
			std::min(size.height, screen.Height() * 0.9f));
		window->MoveOnScreen(B_MOVE_IF_PARTIALLY_OFFSCREEN);
	}
	window->Show();
	snooze(1500000);

	window->Lock();
	BRect frame = window->Frame();
	BRect screen = BScreen(window).Frame();
	printf("%s: window %.0fx%.0f, screen %.0fx%.0f\n", fixed ? "new" : "old",
		frame.Width() + 1, frame.Height() + 1, screen.Width() + 1,
		screen.Height() + 1);
	print_scroll(window->ChildAt(0), 0);
	// what a user gets by making the window bigger
	window->ResizeTo(screen.Width() * 0.9f, screen.Height() * 0.9f);
	window->Unlock();
	snooze(500000);
	window->Lock();
	frame = window->Frame();
	printf("%s, resized to %.0fx%.0f:\n", fixed ? "new" : "old",
		frame.Width() + 1, frame.Height() + 1);
	print_scroll(window->ChildAt(0), 0);
	window->Unlock();

	window->Lock();
	window->Quit();
	return 0;
}
