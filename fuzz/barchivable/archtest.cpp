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
 * 15 BMenu with items, deep archive, added to an ordinary window (run it
 *    under the guarded heap: MALLOC_DEBUG=g with libroot_debug.so)
 * 16 BTextControl deep archive naming its text view also as its layout:
 *    Archive(), attach, delete (guarded heap too)
 * 17 BTextControl as a child of a view whose AllUnarchived() fails:
 *    Archive(), attach, delete
 * 18 the same with a BMenuField
 * 19 the same with a BTabView
 * 20 BTabView deep archive naming the tab view as its tab's view
 * 21 BGridView deep archive, an item in column 1 spanning 2^31 - 1 columns
 * 22 the same, spanning 25000000 columns
 * 28 the same, spanning 2050 columns (a slow layout, not an allocation)
 * 23 BTabView deep archive with two tabs, naming the first tab twice
 * 24 BTabView real deep archive: disable a tab, attach, delete
 * 25 BColorControl real deep archive: set a value, archive, attach, delete
 * 26 BTextControl with a BTextControl child, deep archive without the
 *    outer text view: Archive(), attach, delete
 * 27 the same with a BMenuField in a BMenuField, without the outer menu bar
 * 29 BGroupLayout without a target view: AddView() is refused (so the API
 *    cannot make an item whose view has no parent); delete the view, size
 * 30 BSplitView deep archive without its child list and with one item
 *    weight for two items: the split layout fails, the views are deleted
 * 31 BCardView deep archive whose first view item names no view (a view
 *    token, negative as in fuzz seed 74): the card layout hides it
 * 32 BCardLayout archive without the managed field, naming an item: the
 *    constructor looks it up (no debugger() call); instantiate, delete
 * 33 the same with a BViewLayoutItem naming a view
 * 34 BBitmap archive, 16 x 4 B_RGB32 with a row length of 2^31 - 1: the
 *    size wraps around; write the last row if the bitmap is valid
 * 35 the same without the app_server (B_BITMAP_NO_SERVER_LINK), 16 x 3
 *    with a row length of 0x55555560 (the size wraps to 32 bytes)
 * 36 BDragger archive with a parent relation ("_rel" 2), added to a window
 *    directly (no parent): attach, delete
 * 37 BColorControl real deep archive with a cell size of 786432: attach,
 *    resize to its preferred size, Draw(Bounds()) as a shelf host could
 * 38 BColorControl with a BColorControl child, deep archive without the
 *    outer "_red": the outer one must not take or delete the inner fields
 * 39 BGroupView holding a BSpinner through its label and text view layout
 *    items, real deep archive: must instantiate (the text view item came
 *    back as a label item: unarchiving failed, the layout had no items)
 * 40 BGroupView holding a BSpinner through its label item, deep archive
 *    without the spinner in the child list: the item has no spinner
 * 41 the same with a BTextControl
 * 42 the same with a BMenuField
 * 43 BCardView deep archive whose first view item names the card view
 *    itself (token 0, as in fuzz seed 92 of the libfix25 run): sizing the
 *    layout asked the layout again, until the stack ran out
 * 44 BSlider real archive with hash marks, a frame 1.6e9 pixels wide and
 *    1.5e9 hash marks (fuzz seed 98 of campaign 5): attach, Draw(Bounds())
 * 45 BGroupView with two plain views, real deep archive with both item weights
 *    NaN (fuzz seed 127 of campaign 5): attach, size, draw
 * 46 the same with both weights infinite
 * 47 BSplitView with two plain views, both item weights NaN
 * 48 BTabView deep archive without its container in "_views", the first
 *    tab's view naming the container as its layout (so the container has no
 *    owner and takes that view), the second tab's view failing later
 * 49 the same with the second tab selected
 * 50 BView holding a BTabView whose second tab's view comes before the tab
 *    view in the archive, a later child failing
 * 51 BMenu matrix real archive without "_i_frames": no item added
 * 52 BMenuItem from {"class", "_user_trig"} (no label): in a menu bar, drawn
 * 53 BMenuBar real archive, its item without "_label": drawn 2 pixels wide
 * 54 BTextToolTip from {"class"} only: View(), SetText(), released
 * 55 BMenuBar real archive, its item label ending inside a character:
 *    attached (triggers chosen), drawn; run it under the guarded heap too
 * 56 BSpinner alignment, button style, divider kept by a shallow archive
 * 57 the same with values Archive() cannot write: the defaults, no crash
 * 58 BMenuField disabled, shallow archive: the menu bar is disabled too
 * 59 BSplitView shallow archive, made and deleted 3000 times: no leak
 * 60 BView whose layout comes before it and whose AllUnarchived() ran,
 *    a later view failing: the layout stays the view's (the cleanup
 *    must not delete it); run it under the guarded heap too
 * 70 BTabView next to a view that nothing owns (named only as the layout of
 *    another) and that names a tab's view as its child, a later view failing
 * Set ARCHTEST_DUMP to print the archive that is instantiated.
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include <Application.h>
#include <Bitmap.h>
#include <Button.h>
#include <CardView.h>
#include <ColorControl.h>
#include <Dragger.h>
#include <GridLayout.h>
#include <GridView.h>
#include <GroupLayout.h>
#include <GroupView.h>
#include <Menu.h>
#include <MenuBar.h>
#include <MenuField.h>
#include <MenuItem.h>
#include <Message.h>
#include <OS.h>
#include <Picture.h>
#include <PictureButton.h>
#include <PopUpMenu.h>
#include <Slider.h>
#include <Spinner.h>
#include <SplitView.h>
#include <StringView.h>
#include <TabView.h>
#include <ToolTip.h>

#include <math.h>
#include <TextControl.h>
#include <Window.h>


static BWindow* sWindow;


static void
result(int test, bool pass, const char* what)
{
	printf("%d %s: %s\n", test, pass ? "PASS" : "FAIL", what);
	fflush(stdout);
}


// RAM used by the areas of this team
static size_t
team_ram()
{
	size_t total = 0;
	ssize_t cookie = 0;
	area_info info;
	while (get_next_area_info(B_CURRENT_TEAM, &cookie, &info) == B_OK)
		total += info.ram_size;
	return total;
}


static BArchivable*
make(const BMessage& archive)
{
	BMessage copy(archive);
	if (getenv("ARCHTEST_DUMP") != NULL)
		copy.PrintToStream();
	return instantiate_object(&copy);
}


static void
attach_and_delete(BView* view)
{
	sWindow->Lock();
	sWindow->AddChild(view);
	view->ResizeTo(300, 200);
	view->Layout(true);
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


// The archive of the object with this token, in a managed archive (the
// top-level object is token 0, the others are "_managed_archivable").
static bool
managed_object(const BMessage& archive, int32 token, BMessage& object)
{
	return archive.FindMessage("_managed_archivable", token - 1, &object)
		== B_OK;
}


static void
replace_managed_object(BMessage& archive, int32 token, const BMessage& object)
{
	archive.ReplaceMessage("_managed_archivable", token - 1, &object);
}


static void
archive_attach_and_delete(int test, BArchivable* object)
{
	BView* view = dynamic_cast<BView*>(object);
	if (view == NULL) {
		result(test, false, "not instantiated");
		delete object;
		return;
	}
	BMessage again;
	view->Archive(&again, true);
	// a layout asks for these
	view->MinSize();
	for (int32 i = 0; BView* child = view->ChildAt(i); i++)
		child->MinSize();
	attach_and_delete(view);
	result(test, true, "archived, sized, drawn, deleted");
}


// a real deep archive of the view, both item weights of its layout replaced
static void
weights_case(int test, BView* real, const char* field, float weight)
{
	BMessage archive;
	real->Archive(&archive, true);
	delete real;
	int32 token;
	BMessage layout;
	if (archive.FindInt32("BView:layout", &token) != B_OK
		|| !managed_object(archive, token, layout)
		|| layout.ReplaceFloat(field, 0, weight) != B_OK
		|| layout.ReplaceFloat(field, 1, weight) != B_OK) {
		result(test, false, "no layout with two item weights in the archive");
		return;
	}
	replace_managed_object(archive, token, layout);
	archive_attach_and_delete(test, make(archive));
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
		case 15:
		{
			BMenu* real = new BMenu("m");
			real->AddItem(new BMenuItem("a", new BMessage('a')));
			real->AddItem(new BMenuItem("b", new BMessage('b')));
			BMessage archive;
			real->Archive(&archive, true);
			delete real;
			BView* view = dynamic_cast<BView*>(make(archive));
			if (view == NULL) {
				result(test, false, "not instantiated");
				break;
			}
			attach_and_delete(view);
			result(test, true, "attached, drawn, deleted");
			break;
		}
		case 16:
		{
			BTextControl* real = new BTextControl(BRect(0, 0, 150, 20), "t",
				"label", "text", NULL);
			BMessage archive;
			real->Archive(&archive, true);
			delete real;
			int32 token;
			archive.FindInt32("_views", &token);
			archive.ReplaceInt32("BView:layout", token);
			archive_attach_and_delete(test, make(archive));
			break;
		}
		case 17:
		case 18:
		case 19:
		{
			// a layout token out of range makes the parent's AllUnarchived()
			// fail after it added its child, whose AllUnarchived() is then
			// not called
			BView* real = new BView(BRect(0, 0, 300, 200), "parent", 0, 0);
			if (test == 17) {
				real->AddChild(new BTextControl(BRect(0, 0, 150, 20), "t",
					"label", "text", NULL));
			} else if (test == 18)
				real->AddChild(real_menu_field());
			else {
				BTabView* tabView = new BTabView(BRect(0, 0, 200, 100), "tv");
				tabView->AddTab(new BView(BRect(0, 0, 10, 10), "page", 0, 0));
				real->AddChild(tabView);
			}
			BMessage archive;
			real->Archive(&archive, true);
			delete real;
			archive.ReplaceInt32("BView:layout", 999);
			archive_attach_and_delete(test, make(archive));
			break;
		}
		case 20:
		{
			BTabView* real = new BTabView(BRect(0, 0, 200, 100), "tv");
			real->AddTab(new BView(BRect(0, 0, 10, 10), "page", 0, 0));
			BMessage archive;
			real->Archive(&archive, true);
			delete real;
			// token 0 is the tab view itself
			archive.ReplaceInt32("_view_list", 0, 0);
			archive_attach_and_delete(test, make(archive));
			break;
		}
		case 21:
		case 22:
		case 28:
		{
			BGridView* real = new BGridView();
			real->GridLayout()->AddView(new BButton("b", "grid", NULL), 0, 0);
			BMessage archive;
			real->Archive(&archive, true);
			delete real;
			int32 token;
			BMessage layout;
			if (archive.FindInt32("BView:layout", &token) != B_OK
				|| !managed_object(archive, token, layout)) {
				result(test, false, "no grid layout in the archive");
				break;
			}
			// {x, y, width, height} of the first item
			layout.ReplaceInt32("BGridLayout:item:dimensions", 0, 1);
			layout.ReplaceInt32("BGridLayout:item:dimensions", 2,
				test == 21 ? 0x7fffffff : test == 22 ? 25000000 : 2050);
			replace_managed_object(archive, token, layout);
			archive_attach_and_delete(test, make(archive));
			break;
		}
		case 23:
		case 24:
		{
			BTabView* real = new BTabView(BRect(0, 0, 200, 100), "tv");
			real->AddTab(new BView(BRect(0, 0, 10, 10), "page1", 0, 0));
			real->AddTab(new BView(BRect(0, 0, 10, 10), "page2", 0, 0));
			BMessage archive;
			real->Archive(&archive, true);
			delete real;
			if (test == 23) {
				int32 token;
				archive.FindInt32("_l_items", 0, &token);
				archive.ReplaceInt32("_l_items", 1, token);
				archive_attach_and_delete(test, make(archive));
				break;
			}
			BTabView* tabView = dynamic_cast<BTabView*>(make(archive));
			if (tabView == NULL || tabView->CountTabs() != 2) {
				result(test, false, "no tab view or not two tabs");
				break;
			}
			tabView->TabAt(1)->SetEnabled(false);
			attach_and_delete(tabView);
			result(test, true, "tab disabled, drawn, deleted");
			break;
		}
		case 25:
		{
			BColorControl* real = new BColorControl(BPoint(0, 0),
				B_CELLS_32x8, 8, "c", NULL);
			BMessage archive;
			real->Archive(&archive, true);
			delete real;
			BColorControl* control
				= dynamic_cast<BColorControl*>(make(archive));
			if (control == NULL) {
				result(test, false, "not instantiated");
				break;
			}
			control->SetValue(0x10203000);
			archive_attach_and_delete(test, control);
			break;
		}
		case 29:
		{
			BGroupLayout* layout = new BGroupLayout(B_HORIZONTAL);
			BView* view = new BView("v", 0);
			layout->AddView(view);
			delete view;
			layout->MinSize();
			int32 items = layout->CountItems();
			for (int32 i = items - 1; i >= 0; i--)
				delete layout->RemoveItem(i);
			delete layout;
			char what[64];
			snprintf(what, sizeof(what), "items left %ld, sized, deleted",
				(long)items);
			result(test, items == 0, what);
			break;
		}
		case 30:
		{
			BSplitView* real = new BSplitView(B_VERTICAL);
			real->AddChild(new BStringView("l", "left"));
			real->AddChild(new BStringView("r", "right"));
			BMessage archive;
			real->Archive(&archive, true);
			delete real;
			int32 token;
			BMessage layout;
			if (archive.FindInt32("BView:layout", &token) != B_OK
				|| !managed_object(archive, token, layout)) {
				result(test, false, "no split layout in the archive");
				break;
			}
			layout.RemoveData("BSplitLayout:item:weight", 1);
			replace_managed_object(archive, token, layout);
			archive.RemoveName("_views");
			archive_attach_and_delete(test, make(archive));
			break;
		}
		case 31:
		{
			BCardView* real = new BCardView("cards");
			real->AddChild(new BStringView("a", "first"));
			real->AddChild(new BStringView("b", "second"));
			BMessage archive;
			real->Archive(&archive, true);
			delete real;
			int32 layoutToken, itemToken;
			BMessage layout, item;
			if (archive.FindInt32("BView:layout", &layoutToken) != B_OK
				|| !managed_object(archive, layoutToken, layout)
				|| layout.FindInt32("BLayout:items", 0, &itemToken) != B_OK
				|| !managed_object(archive, itemToken, item)) {
				result(test, false, "no card layout item in the archive");
				break;
			}
			item.ReplaceInt32("BViewLayoutItem:view", (int32)0x8f4f64d0);
			replace_managed_object(archive, itemToken, item);
			archive_attach_and_delete(test, make(archive));
			break;
		}
		case 32:
		case 33:
		{
			// as a shelf gets it from another team; the field names are
			// those of a managed archive, the managed field itself is not
			// there
			BMessage archive;
			if (test == 32) {
				archive.AddString("class", "BCardLayout");
				archive.AddInt32("BLayout:items", 1);
			} else {
				archive.AddString("class", "BViewLayoutItem");
				archive.AddInt32("BViewLayoutItem:view", 1);
			}
			BArchivable* object = make(archive);
			bool made = object != NULL;
			delete object;
			result(test, true, made ? "instantiated, deleted"
				: "not instantiated");
			break;
		}
		case 34:
		case 35:
		{
			BMessage archive;
			archive.AddString("class", "BBitmap");
			archive.AddRect("_frame", BRect(0, 0, 15, test == 34 ? 3 : 2));
			archive.AddInt32("_cspace", B_RGB32);
			archive.AddInt32("_bmflags",
				test == 34 ? 0 : B_BITMAP_NO_SERVER_LINK);
			archive.AddInt32("_rowbytes",
				test == 34 ? 0x7fffffff : 0x55555560);
			BBitmap* bitmap = dynamic_cast<BBitmap*>(make(archive));
			if (bitmap == NULL || bitmap->InitCheck() != B_OK) {
				delete bitmap;
				result(test, true, "refused");
				break;
			}
			// a valid bitmap has all its rows
			uint8* lastRow = (uint8*)bitmap->Bits()
				+ (size_t)bitmap->Bounds().IntegerHeight()
					* bitmap->BytesPerRow();
			memset(lastRow, 0, 16 * 4);
			delete bitmap;
			result(test, true, "valid, last row written, deleted");
			break;
		}
		case 36:
		{
			BDragger* real = new BDragger(BRect(0, 0, 7, 7), NULL);
			BMessage archive;
			real->Archive(&archive);
			delete real;
			// 2: TARGET_IS_PARENT
			archive.RemoveName("_rel");
			archive.AddInt32("_rel", 2);
			archive_attach_and_delete(test, make(archive));
			break;
		}
		case 37:
		{
			BColorControl* real = new BColorControl(BPoint(0, 0),
				B_CELLS_32x8, 8, "c", NULL);
			BMessage archive;
			real->Archive(&archive, true);
			delete real;
			archive.ReplaceFloat("_csize", 786432);
			BView* view = dynamic_cast<BView*>(make(archive));
			if (view == NULL) {
				result(test, false, "not instantiated");
				break;
			}
			// as a shelf: its preferred size, then all of it drawn
			sWindow->Lock();
			sWindow->AddChild(view);
			view->ResizeToPreferred();
			float width = view->Bounds().Width();
			view->Draw(view->Bounds());
			view->Sync();
			view->RemoveSelf();
			sWindow->Unlock();
			delete view;
			char text[64];
			snprintf(text, sizeof(text), "%.0f pixels wide, drawn, deleted",
				width);
			result(test, true, text);
			break;
		}
		case 38:
		{
			BColorControl* real = new BColorControl(BPoint(0, 0),
				B_CELLS_32x8, 8, "outer", NULL);
			real->AddChild(new BColorControl(BPoint(0, 0), B_CELLS_32x8, 8,
				"inner", NULL));
			BMessage archive;
			real->Archive(&archive, true);
			delete real;
			// the outer control's "_red" is its first child
			archive.RemoveData("_views", 0);
			BColorControl* control
				= dynamic_cast<BColorControl*>(make(archive));
			if (control == NULL) {
				result(test, false, "not instantiated");
				break;
			}
			BColorControl* inner = dynamic_cast<BColorControl*>(
				control->FindView("inner"));
			if (inner != NULL)
				inner->SetValue(0x10203000);
			control->SetValue(0x30201000);
			archive_attach_and_delete(test, control);
			break;
		}
		case 39:
		{
			BGroupView* real = new BGroupView(B_HORIZONTAL);
			BSpinner* spinner = new BSpinner("spinner", "Count:", NULL);
			real->GroupLayout()->AddItem(spinner->CreateLabelLayoutItem());
			real->GroupLayout()->AddItem(
				spinner->CreateTextViewLayoutItem());
			BMessage archive;
			real->Archive(&archive, true);
			delete real;
			BView* view = dynamic_cast<BView*>(make(archive));
			if (view == NULL || view->CountChildren() != 1
				|| view->GetLayout() == NULL
				|| view->GetLayout()->CountItems() != 2) {
				delete view;
				result(test, false, "no view or no layout items");
				break;
			}
			archive_attach_and_delete(test, view);
			break;
		}
		case 40:
		case 41:
		case 42:
		{
			BGroupView* real = new BGroupView(B_HORIZONTAL);
			BLayoutItem* item;
			if (test == 40) {
				item = (new BSpinner("s", "Count:", NULL))
					->CreateLabelLayoutItem();
			} else if (test == 41) {
				item = (new BTextControl("t", "Name:", "", NULL))
					->CreateLabelLayoutItem();
			} else {
				item = (new BMenuField("m", "Kind:", new BPopUpMenu("k")))
					->CreateLabelLayoutItem();
			}
			real->GroupLayout()->AddItem(item);
			BMessage archive;
			real->Archive(&archive, true);
			delete real;
			// the control is the only child; without it nothing sets the
			// item's control
			if (archive.RemoveName("_views") != B_OK) {
				result(test, false, "no child list in the archive");
				break;
			}
			archive_attach_and_delete(test, make(archive));
			break;
		}
		case 43:
		{
			BCardView* real = new BCardView("cards");
			real->AddChild(new BStringView("a", "first"));
			real->AddChild(new BStringView("b", "second"));
			BMessage archive;
			real->Archive(&archive, true);
			delete real;
			int32 layoutToken, itemToken;
			BMessage layout, item;
			if (archive.FindInt32("BView:layout", &layoutToken) != B_OK
				|| !managed_object(archive, layoutToken, layout)
				|| layout.FindInt32("BLayout:items", 0, &itemToken) != B_OK
				|| !managed_object(archive, itemToken, item)) {
				result(test, false, "no card layout item in the archive");
				break;
			}
			// the top object, the card view
			item.ReplaceInt32("BViewLayoutItem:view", 0);
			replace_managed_object(archive, itemToken, item);
			archive_attach_and_delete(test, make(archive));
			break;
		}
		case 44:
		{
			BSlider* real = new BSlider(BRect(0, 0, 200, 40), "s", "label",
				NULL, 0, 100);
			real->SetHashMarks(B_HASH_MARKS_BOTH);
			real->SetHashMarkCount(11);
			BMessage archive;
			real->Archive(&archive, true);
			delete real;
			archive.ReplaceRect("_frame", BRect(0, 0, 1.6e9, 40));
			archive.ReplaceInt32("_hashcount", 1500000000);
			BView* view = dynamic_cast<BView*>(make(archive));
			if (view == NULL) {
				result(test, false, "not instantiated");
				break;
			}
			sWindow->Lock();
			sWindow->AddChild(view);
			view->Draw(view->Bounds());
			view->Sync();
			view->RemoveSelf();
			sWindow->Unlock();
			delete view;
			result(test, true, "drawn, deleted");
			break;
		}
		case 45:
		case 46:
		{
			BGroupView* real = new BGroupView(B_HORIZONTAL);
			// plain views have no maximum size, so the layout distributes
			// the space by weight
			real->AddChild(new BView("a", B_WILL_DRAW));
			real->AddChild(new BView("b", B_WILL_DRAW));
			float zero = 0;
			weights_case(test, real, "BGroupLayout:item:weight",
				test == 45 ? zero / zero : 1 / zero);
			break;
		}
		case 47:
		{
			BSplitView* real = new BSplitView(B_HORIZONTAL);
			real->AddChild(new BView("l", B_WILL_DRAW));
			real->AddChild(new BView("r", B_WILL_DRAW));
			float zero = 0;
			weights_case(test, real, "BSplitLayout:item:weight", zero / zero);
			break;
		}
		case 48:
		case 49:
		{
			// As fuzzed input c14/143.bin: the tab view does not name its
			// container view as its child, and the first tab's view names the
			// container as its layout. So the container is made but has no
			// owner, and takes the first tab's view as its child (in 49 the
			// view of the tab that is not selected). The second tab's view,
			// later in the archive, names a layout token out of range: its
			// AllUnarchived() fails, and the unarchiver deletes the objects
			// that have no owner.
			BTabView* real = new BTabView(BRect(0, 0, 200, 100), "tv");
			real->AddTab(new BView(BRect(0, 0, 10, 10), "page1", 0, 0));
			real->AddTab(new BView(BRect(0, 0, 10, 10), "page2", 0, 0));
			real->Select(0);
			BMessage archive;
			real->Archive(&archive, true);
			delete real;
			int32 container, page, page2;
			BMessage pageArchive, page2Archive;
			if (archive.FindInt32("_views", 0, &container) != B_OK
				|| archive.FindInt32("_view_list", 0, &page) != B_OK
				|| archive.FindInt32("_view_list", 1, &page2) != B_OK
				|| page2 < container
				|| !managed_object(archive, page, pageArchive)
				|| !managed_object(archive, page2, page2Archive)) {
				result(test, false, "unexpected tab view archive");
				break;
			}
			archive.RemoveName("_views");
			pageArchive.RemoveName("BView:layout");
			pageArchive.AddInt32("BView:layout", container);
			replace_managed_object(archive, page, pageArchive);
			page2Archive.RemoveName("BView:layout");
			page2Archive.AddInt32("BView:layout", 999);
			replace_managed_object(archive, page2, page2Archive);
			if (test == 49)
				archive.ReplaceInt32("_sel", 1);
			archive_attach_and_delete(test, make(archive));
			break;
		}
		case 50:
		{
			// The second tab's view comes before the tab view in the archive,
			// so its AllUnarchived() has run when the tab takes it; a later
			// child of the parent fails, and the unarchiver deletes what has
			// no owner.
			BView* real = new BView(BRect(0, 0, 300, 200), "parent", 0, 0);
			real->AddChild(new BView(BRect(0, 0, 10, 10), "x", 0, 0));
			BTabView* tabView = new BTabView(BRect(0, 0, 200, 100), "tv");
			tabView->AddTab(new BView(BRect(0, 0, 10, 10), "page1", 0, 0));
			tabView->AddTab(new BView(BRect(0, 0, 10, 10), "page2", 0, 0));
			real->AddChild(tabView);
			real->AddChild(new BView(BRect(0, 0, 10, 10), "fails", 0, 0));
			BMessage archive;
			real->Archive(&archive, true);
			delete real;
			int32 x, tabs, fails;
			BMessage tabsArchive, failsArchive;
			if (archive.FindInt32("_views", 0, &x) != B_OK
				|| archive.FindInt32("_views", 1, &tabs) != B_OK
				|| archive.FindInt32("_views", 2, &fails) != B_OK
				|| x > tabs || !managed_object(archive, tabs, tabsArchive)
				|| !managed_object(archive, fails, failsArchive)) {
				result(test, false, "unexpected archive");
				break;
			}
			archive.RemoveData("_views", 0);
			tabsArchive.ReplaceInt32("_view_list", 1, x);
			replace_managed_object(archive, tabs, tabsArchive);
			failsArchive.RemoveName("BView:layout");
			failsArchive.AddInt32("BView:layout", 999);
			replace_managed_object(archive, fails, failsArchive);
			archive_attach_and_delete(test, make(archive));
			break;
		}
		case 51:
		{
			// a real matrix menu whose archive lost the item frames
			BMenu* real = new BMenu("matrix", 200, 100);
			real->AddItem(new BMenuItem("a", NULL), BRect(0, 0, 90, 20));
			real->AddItem(new BMenuItem("b", NULL), BRect(100, 0, 190, 20));
			BMessage archive;
			real->Archive(&archive, true);
			delete real;
			archive.RemoveName("_i_frames");
			BArchivable* object = make(archive);
			BMenu* menu = dynamic_cast<BMenu*>(object);
			if (menu == NULL) {
				result(test, false, "not instantiated");
				delete object;
				break;
			}
			int32 count = menu->CountItems();
			delete menu;
			result(test, count == 0, "items without a frame not added");
			break;
		}
		case 52:
		{
			// an item without a label, with a trigger
			BMessage archive;
			archive.AddString("class", "BMenuItem");
			archive.AddInt32("_user_trig", 'a');
			BArchivable* object = make(archive);
			BMenuItem* item = dynamic_cast<BMenuItem*>(object);
			if (item == NULL) {
				result(test, false, "not instantiated");
				delete object;
				break;
			}
			BMenuBar* bar = new BMenuBar(BRect(0, 0, 100, 20), "bar");
			bar->AddItem(item);
			attach_and_delete(bar);
			result(test, true, "added to a menu bar, drawn, deleted");
			break;
		}
		case 53:
		{
			// a real menu bar whose item lost its label, drawn narrower than
			// its padding, which makes the item truncate its label
			BMenuBar* real = new BMenuBar(BRect(0, 0, 100, 20), "bar");
			real->AddItem(new BMenuItem("label", NULL));
			BMessage archive;
			real->Archive(&archive, true);
			delete real;
			BMessage item;
			if (archive.FindMessage("_items", 0, &item) != B_OK) {
				result(test, false, "no item in the archive");
				break;
			}
			item.RemoveName("_label");
			archive.ReplaceMessage("_items", 0, &item);
			BMenuBar* bar = dynamic_cast<BMenuBar*>(make(archive));
			if (bar == NULL) {
				result(test, false, "not instantiated");
				break;
			}
			sWindow->Lock();
			sWindow->AddChild(bar);
			bar->SetResizingMode(B_FOLLOW_NONE);
			bar->ResizeTo(2, 20);
			bar->Draw(bar->Bounds());
			bar->Sync();
			bar->RemoveSelf();
			sWindow->Unlock();
			delete bar;
			result(test, true, "drawn 2 pixels wide, deleted");
			break;
		}
		case 54:
		{
			// a text tool tip from {"class"} only: its view is used, then it
			// is released
			BMessage archive;
			archive.AddString("class", "BTextToolTip");
			BArchivable* object = make(archive);
			BTextToolTip* tip = dynamic_cast<BTextToolTip*>(object);
			if (tip == NULL) {
				result(test, false, "not instantiated");
				delete object;
				break;
			}
			bool hasView = tip->View() != NULL;
			tip->SetText("tip");
			bool text = strcmp(tip->Text(), "tip") == 0;
			tip->ReleaseReference();
			result(test, hasView && text, "view made, text set, released");
			break;
		}
		case 70:
		{
			// A view that nothing owns (only named as the layout of another)
			// names the view of a tab as its child. A later object fails, so
			// the unarchiver deletes the first view, with its children; the
			// tab deletes its view too.
			BView* real = new BView(BRect(0, 0, 300, 200), "parent", 0, 0);
			BTabView* tabView = new BTabView(BRect(0, 0, 200, 100), "tv");
			tabView->AddTab(new BView(BRect(0, 0, 10, 10), "page1", 0, 0));
			tabView->AddTab(new BView(BRect(0, 0, 10, 10), "page2", 0, 0));
			tabView->Select(0);
			real->AddChild(tabView);
			real->AddChild(new BView(BRect(0, 0, 10, 10), "taker", 0, 0));
			real->AddChild(new BView(BRect(0, 0, 10, 10), "fails", 0, 0));
			real->AddChild(new BView(BRect(0, 0, 10, 10), "namer", 0, 0));
			BMessage archive;
			real->Archive(&archive, true);
			delete real;
			int32 tabs, taker, fails, namer, page2;
			BMessage tabsArchive, takerArchive, failsArchive, namerArchive;
			if (archive.FindInt32("_views", 0, &tabs) != B_OK
				|| archive.FindInt32("_views", 1, &taker) != B_OK
				|| archive.FindInt32("_views", 2, &fails) != B_OK
				|| archive.FindInt32("_views", 3, &namer) != B_OK
				|| !managed_object(archive, tabs, tabsArchive)
				|| !managed_object(archive, taker, takerArchive)
				|| !managed_object(archive, fails, failsArchive)
				|| !managed_object(archive, namer, namerArchive)
				|| tabsArchive.FindInt32("_view_list", 1, &page2) != B_OK
				|| tabs > taker || taker > fails || fails > namer) {
				result(test, false, "unexpected archive");
				break;
			}
			archive.RemoveData("_views", 1);
			takerArchive.RemoveName("_views");
			takerArchive.AddInt32("_views", page2);
			replace_managed_object(archive, taker, takerArchive);
			failsArchive.RemoveName("BView:layout");
			failsArchive.AddInt32("BView:layout", 999);
			replace_managed_object(archive, fails, failsArchive);
			namerArchive.RemoveName("BView:layout");
			namerArchive.AddInt32("BView:layout", taker);
			replace_managed_object(archive, namer, namerArchive);
			archive_attach_and_delete(test, make(archive));
			break;
		}
		case 55:
		{
			// a real menu bar whose item label ends inside a character (a
			// lead byte for three bytes, then one): attached, which picks
			// the triggers; run it under the guarded heap
			BMenuBar* real = new BMenuBar(BRect(0, 0, 100, 20), "bar");
			real->AddItem(new BMenuItem("label", NULL));
			BMessage archive;
			real->Archive(&archive, true);
			delete real;
			BMessage item;
			if (archive.FindMessage("_items", 0, &item) != B_OK) {
				result(test, false, "no item in the archive");
				break;
			}
			item.ReplaceString("_label", "\xe2\x82");
			archive.ReplaceMessage("_items", 0, &item);
			BView* bar = dynamic_cast<BView*>(make(archive));
			if (bar == NULL) {
				result(test, false, "not instantiated");
				break;
			}
			attach_and_delete(bar);
			result(test, true, "attached, drawn, deleted");
			break;
		}
		case 56:
		case 57:
		{
			// a spinner with right alignment, vertical arrows, divider 40:
			// 56 keeps them through a shallow archive; 57 changes them to
			// values Archive() cannot write and gets the defaults
			BSpinner* real = new BSpinner(BRect(0, 0, 200, 30), "spinner",
				"Count:", NULL);
			real->SetAlignment(B_ALIGN_RIGHT);
			real->SetButtonStyle(SPINNER_BUTTON_VERTICAL_ARROWS);
			real->SetDivider(40);
			BSpinner* plain = new BSpinner(BRect(0, 0, 200, 30), "d",
				"Count:", NULL);
			float defaultDivider = plain->Divider();
			delete plain;
			BMessage archive;
			real->Archive(&archive, false);
			delete real;
			if (test == 57) {
				archive.ReplaceInt32("_align", 7);
				archive.ReplaceInt32("_button_style", 99);
				archive.ReplaceFloat("_divider", NAN);
			}
			BSpinner* spinner = dynamic_cast<BSpinner*>(make(archive));
			if (spinner == NULL) {
				result(test, false, "not instantiated");
				break;
			}
			bool ok;
			char text[160];
			snprintf(text, sizeof(text), "alignment %d, style %d, divider %g",
				(int)spinner->Alignment(), (int)spinner->ButtonStyle(),
				spinner->Divider());
			if (test == 56) {
				ok = spinner->Alignment() == B_ALIGN_RIGHT
					&& spinner->ButtonStyle() == SPINNER_BUTTON_VERTICAL_ARROWS
					&& spinner->Divider() == 40;
			} else {
				ok = spinner->Alignment() == B_ALIGN_LEFT
					&& spinner->ButtonStyle() == SPINNER_BUTTON_PLUS_MINUS
					&& spinner->Divider() == defaultDivider;
			}
			attach_and_delete(spinner);
			result(test, ok, text);
			break;
		}
		case 58:
		{
			// a disabled menu field, shallow archive: the menu bar that
			// AllUnarchived() makes must be disabled too
			BMenuField* real = real_menu_field();
			real->SetEnabled(false);
			BMessage archive;
			real->Archive(&archive, false);
			delete real;
			BMenuField* field = dynamic_cast<BMenuField*>(make(archive));
			if (field == NULL || field->MenuBar() == NULL) {
				result(test, false, "no menu field or no menu bar");
				break;
			}
			char text[120];
			snprintf(text, sizeof(text), "field enabled %d, menu bar enabled %d",
				field->IsEnabled(), field->MenuBar()->IsEnabled());
			bool ok = !field->IsEnabled() && !field->MenuBar()->IsEnabled();
			attach_and_delete(field);
			result(test, ok, text);
			break;
		}
		case 59:
		{
			// a BSplitView from a shallow archive, made and deleted 3000
			// times: the heap must not grow (one lost split layout each time
			// grew it by 1.8 MB)
			BSplitView* real = new BSplitView(B_HORIZONTAL);
			BMessage archive;
			real->Archive(&archive, false);
			delete real;
			for (int32 i = 0; i < 200; i++)
				delete make(archive);
			size_t before = team_ram();
			for (int32 i = 0; i < 3000; i++)
				delete make(archive);
			size_t after = team_ram();
			char text[120];
			snprintf(text, sizeof(text), "heap grew by %ld KiB in 3000 rounds",
				after > before ? (long)((after - before) / 1024) : 0L);
			result(test, after < before + 256 * 1024, text);
			break;
		}
		case 60:
		{
			// tokens: 0 a view holding 2 and 3; 1 a group layout; 2 a view
			// whose layout is 1; 3 a view whose layout field names 2 (not a
			// layout), so unarchiving fails after 2 took its layout, whose
			// AllUnarchived() had run already. The layout must stay 2's: the
			// cleanup must not delete it (BLayout's destructor would take it
			// from the view).
			BMessage layout;
			BGroupLayout* realLayout = new BGroupLayout(B_HORIZONTAL);
			realLayout->Archive(&layout, false);
			delete realLayout;
			layout.RemoveName("_managed_archive");
			layout.RemoveName("_managed_archivable");
			BMessage views[3];
			const char* names[3] = { "top", "b", "c" };
			for (int32 i = 0; i < 3; i++) {
				BView* real = new BView(BRect(0, 0, 100, 50), names[i],
					B_FOLLOW_NONE, B_WILL_DRAW);
				real->Archive(&views[i], false);
				delete real;
				views[i].RemoveName("_managed_archive");
				views[i].RemoveName("_managed_archivable");
				views[i].RemoveName("BView:layout");
				views[i].RemoveName("_views");
			}
			views[0].AddInt32("_views", 2);
			views[0].AddInt32("_views", 3);
			views[0].AddInt32("BView:layout", -1);
			views[1].AddInt32("BView:layout", 1);
			views[2].AddInt32("BView:layout", 2);
			BMessage archive(views[0]);
			archive.AddBool("_managed_archive", true);
			archive.AddMessage("_managed_archivable", &layout);
			archive.AddMessage("_managed_archivable", &views[1]);
			archive.AddMessage("_managed_archivable", &views[2]);
			BView* top = dynamic_cast<BView*>(make(archive));
			if (top == NULL) {
				result(test, false, "not instantiated");
				break;
			}
			BView* b = top->FindView("b");
			char text[120];
			snprintf(text, sizeof(text), "b found %d, b has a layout %d",
				b != NULL, b != NULL && b->GetLayout() != NULL);
			bool ok = b != NULL && b->GetLayout() != NULL;
			// deleting top deletes b and its layout
			delete top;
			result(test, ok, text);
			break;
		}
		case 26:
		case 27:
		{
			// the outer control's own text view or menu bar (its first
			// child) is left out of the archive's child list, so only the
			// nested control's one has that name
			BView* real;
			if (test == 26) {
				real = new BTextControl(BRect(0, 0, 300, 40), "outer",
					"label", "text", NULL);
				real->AddChild(new BTextControl(BRect(0, 0, 150, 20),
					"inner", "label", "text", NULL));
			} else {
				real = real_menu_field();
				real->AddChild(real_menu_field());
			}
			BMessage archive;
			real->Archive(&archive, true);
			delete real;
			archive.RemoveData("_views", 0);
			archive_attach_and_delete(test, make(archive));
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
