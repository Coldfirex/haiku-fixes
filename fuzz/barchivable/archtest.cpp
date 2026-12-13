/*
 * archtest: one check per archive fix, run as "archtest <n>" in its own
 * process (a crash or a debugger() call shows as a missing PASS/FAIL line;
 * the debugger message is in the syslog). Builds with gcc2 too.
 *
 *  1 BColorControl from {"class"} only: instantiate, attach, delete
 *  2 BColorControl with "_layout" 0 and a "_red" child that is a BStringView
 *  3 BMenuField from {"class"} only: instantiate, delete
 *  4 BMenuField deep archive: one menu bar item after unarchiving, delete
 *  5 BMenuField shallow archive: has a menu bar, attach, delete
 *  6 BPictureButton from {"class"} only: Archive(deep)
 *  7 BPictureButton disabled, no disabled pictures: Draw()
 *  8 BSplitView shallow archive: add two children, attach, delete
 *  9 BSplitView from {"class"} only (not managed): the same
 * 10 BView deep archive naming its child twice: one child, attach, delete
 * 11 BTextControl deep archive, bad layout token: Archive(), attach, delete
 * 12 BTabView deep archive, bad layout token: the same
 * 13 BGroupView with a nested layout, deep archive: still unarchives (2 items)
 * 14 the same, the outer layout also naming the inner layout's items
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include <Application.h>
#include <Button.h>
#include <ColorControl.h>
#include <GroupLayout.h>
#include <GroupView.h>
#include <Menu.h>
#include <MenuBar.h>
#include <MenuField.h>
#include <MenuItem.h>
#include <Message.h>
#include <Picture.h>
#include <PictureButton.h>
#include <PopUpMenu.h>
#include <SplitView.h>
#include <StringView.h>
#include <TabView.h>
#include <TextControl.h>
#include <Window.h>


static BWindow* sWindow;


static void
result(int test, bool pass, const char* what)
{
	printf("%d %s: %s\n", test, pass ? "PASS" : "FAIL", what);
	fflush(stdout);
}


static BArchivable*
make(const BMessage& archive)
{
	BMessage copy(archive);
	return instantiate_object(&copy);
}


static void
attach_and_delete(BView* view)
{
	sWindow->Lock();
	sWindow->AddChild(view);
	view->Invalidate();
	view->Draw(view->Bounds());
	view->Sync();
	view->RemoveSelf();
	sWindow->Unlock();
	delete view;
}


static BMenuField*
real_menu_field()
{
	BPopUpMenu* menu = new BPopUpMenu("p");
	menu->AddItem(new BMenuItem("a", new BMessage('a')));
	menu->AddItem(new BMenuItem("b", new BMessage('b')));
	return new BMenuField(BRect(0, 0, 150, 20), "f", "label", menu);
}


static void
run_test(int test)
{
	BMessage minimal(B_ARCHIVED_OBJECT);
	switch (test) {
		case 1:
		{
			minimal.AddString("class", "BColorControl");
			BView* view = dynamic_cast<BView*>(make(minimal));
			if (view == NULL) {
				result(test, false, "not instantiated");
				break;
			}
			attach_and_delete(view);
			result(test, true, "instantiated, drawn, deleted");
			break;
		}
		case 2:
		{
			BColorControl* real = new BColorControl(BPoint(0, 0),
				B_CELLS_32x8, 8, "c", NULL);
			BMessage archive;
			real->Archive(&archive, true);
			delete real;
			archive.ReplaceInt32("_layout", 0);
			// the first child (_red) replaced by a string view of that name
			BStringView* other = new BStringView(BRect(0, 0, 10, 10), "_red",
				"x");
			BMessage otherArchive;
			other->Archive(&otherArchive, true);
			delete other;
			archive.ReplaceMessage("_views", 0, &otherArchive);
			BView* view = dynamic_cast<BView*>(make(archive));
			if (view == NULL) {
				result(test, false, "not instantiated");
				break;
			}
			attach_and_delete(view);
			result(test, true, "instantiated, drawn, deleted");
			break;
		}
		case 3:
		{
			minimal.AddString("class", "BMenuField");
			BArchivable* object = make(minimal);
			delete object;
			result(test, object != NULL, "instantiated, deleted");
			break;
		}
		case 4:
		case 5:
		{
			BMenuField* real = real_menu_field();
			BMessage archive;
			real->Archive(&archive, test == 4);
			delete real;
			BMenuField* field = dynamic_cast<BMenuField*>(make(archive));
			if (field == NULL || field->MenuBar() == NULL) {
				result(test, false, "no menu field or no menu bar");
				break;
			}
			int32 items = field->MenuBar()->CountItems();
			attach_and_delete(field);
			char text[80];
			sprintf(text, "menu bar items %ld, attached, deleted",
				(long)items);
			result(test, items == 1, text);
			break;
		}
		case 6:
		{
			minimal.AddString("class", "BPictureButton");
			BArchivable* object = make(minimal);
			if (object == NULL) {
				result(test, false, "not instantiated");
				break;
			}
			BMessage again;
			object->Archive(&again, true);
			delete object;
			result(test, true, "archived, deleted");
			break;
		}
		case 8:
		case 9:
		{
			BArchivable* object;
			if (test == 8) {
				BSplitView* real = new BSplitView(B_VERTICAL);
				BMessage archive;
				real->Archive(&archive, false);
				delete real;
				object = make(archive);
			} else {
				minimal.AddString("class", "BSplitView");
				object = make(minimal);
			}
			BSplitView* split = dynamic_cast<BSplitView*>(object);
			if (split == NULL) {
				result(test, false, "not instantiated");
				break;
			}
			split->AddChild(new BView("a", 0));
			split->AddChild(new BView("b", 0));
			attach_and_delete(split);
			result(test, true, "two children added, drawn, deleted");
			break;
		}
		case 10:
		{
			// the same child named twice
			BView* real = new BView(BRect(0, 0, 50, 50), "parent", 0, 0);
			real->AddChild(new BView(BRect(0, 0, 10, 10), "child", 0, 0));
			BMessage archive;
			real->Archive(&archive, true);
			delete real;
			int32 token;
			archive.FindInt32("_views", &token);
			archive.AddInt32("_views", token);
			BView* view = dynamic_cast<BView*>(make(archive));
			if (view == NULL) {
				result(test, false, "not instantiated");
				break;
			}
			int32 children = view->CountChildren();
			attach_and_delete(view);
			char text[80];
			sprintf(text, "children %ld, attached, deleted", (long)children);
			result(test, children == 1, text);
			break;
		}
		case 11:
		case 12:
		{
			// a layout token out of range makes BView::AllUnarchived() fail
			BView* real;
			if (test == 11) {
				real = new BTextControl(BRect(0, 0, 150, 20), "t", "label",
					"text", NULL);
			} else {
				BTabView* tabView = new BTabView(BRect(0, 0, 200, 100), "tv");
				tabView->AddTab(new BView(BRect(0, 0, 10, 10), "page", 0, 0));
				real = tabView;
			}
			BMessage archive;
			real->Archive(&archive, true);
			delete real;
			archive.ReplaceInt32("BView:layout", 999);
			BView* view = dynamic_cast<BView*>(make(archive));
			if (view == NULL) {
				result(test, false, "not instantiated");
				break;
			}
			BMessage again;
			view->Archive(&again, true);
			attach_and_delete(view);
			result(test, true, "archived, drawn, deleted");
			break;
		}
		case 13:
		case 14:
		{
			// 13: a real group view with a nested layout must still
			// unarchive; 14: the same with the nested layout's items named
			// again by the outer layout
			BGroupView* real = new BGroupView(B_VERTICAL);
			BGroupLayout* inner = new BGroupLayout(B_HORIZONTAL);
			real->GroupLayout()->AddItem(inner);
			inner->AddView(new BButton("b1", "one", NULL));
			inner->AddView(new BButton("b2", "two", NULL));
			real->GroupLayout()->AddView(new BStringView("s", "text"));
			BMessage archive;
			real->Archive(&archive, true);
			delete real;
			if (test == 14) {
				// find the inner layout's archive and add its items to the
				// outer layout's archive too
				int32 layoutToken;
				archive.FindInt32("BView:layout", &layoutToken);
				BMessage objects;
				char* name;
				type_code type;
				int32 count;
				for (int32 i = 0; archive.GetInfo(B_MESSAGE_TYPE, i, &name,
						&type, &count) == B_OK; i++) {
					if (strcmp(name, "_managed_archivable") != 0)
						continue;
					BMessage outer;
					archive.FindMessage(name, layoutToken - 1, &outer);
					BMessage innerArchive;
					int32 innerToken;
					outer.FindInt32("BLayout:items", 0, &innerToken);
					archive.FindMessage(name, innerToken - 1, &innerArchive);
					int32 item;
					for (int32 j = 0; innerArchive.FindInt32("BLayout:items",
							j, &item) == B_OK; j++) {
						outer.AddInt32("BLayout:items", item);
						outer.AddFloat("BGroupLayout:item:weight", 1.0f);
					}
					archive.ReplaceMessage(name, layoutToken - 1, &outer);
					break;
				}
			}
			BGroupView* view = dynamic_cast<BGroupView*>(make(archive));
			if (view == NULL) {
				result(test, false, "not instantiated");
				break;
			}
			int32 items = view->GroupLayout() != NULL
				? view->GroupLayout()->CountItems() : -1;
			BMessage again;
			view->Archive(&again, true);
			attach_and_delete(view);
			char text[80];
			sprintf(text, "outer items %ld, archived, drawn, deleted",
				(long)items);
			result(test, test == 14 || items == 2, text);
			break;
		}
		case 7:
		{
			BPicture picture;
			BPictureButton* real = new BPictureButton(BRect(0, 0, 20, 20),
				"pb", &picture, &picture, NULL);
			BMessage archive;
			real->Archive(&archive, true);
			delete real;
			archive.RemoveName("_d_on");
			archive.RemoveName("_d_off");
			BPictureButton* button
				= dynamic_cast<BPictureButton*>(make(archive));
			if (button == NULL) {
				result(test, false, "not instantiated");
				break;
			}
			button->SetEnabled(false);
			attach_and_delete(button);
			result(test, true, "disabled, drawn, deleted");
			break;
		}
	}
}


static int sTest;


static int32
test_thread(void*)
{
	run_test(sTest);
	be_app->PostMessage(B_QUIT_REQUESTED);
	return 0;
}


int
main(int argc, char** argv)
{
	if (argc != 2)
		return 1;
	sTest = atoi(argv[1]);

	BApplication app("application/x-vnd.test-archtest");
	sWindow = new BWindow(BRect(-3000, -3000, -2600, -2700), "archtest",
		B_NO_BORDER_WINDOW_LOOK, B_NORMAL_WINDOW_FEEL, B_AVOID_FOCUS);
	sWindow->Show();
	resume_thread(spawn_thread(test_thread, "test", B_NORMAL_PRIORITY, NULL));
	app.Run();
		// quitting the application closed the window
	return 0;
}
