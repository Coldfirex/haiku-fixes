/*
 * fuzzarch: fuzz the instantiation of archived objects (instantiate_object()
 * and the archive constructors of the classes in libbe), as done for
 * replicants dropped on a shelf (Tracker's desktop, Deskbar) and for
 * archives read from disk.
 *
 * Seeds are archives of real objects of each class. Each input is a seed
 * with its fields mutated through the BMessage API (dropped, duplicated,
 * retyped, bytes changed, extreme values, nested archives changed the same
 * way, class names swapped), flattened, and unflattened again, so that only
 * messages a sender could deliver are used. The result is instantiated, and
 * the object is used: archived again, and views are attached to an
 * off-screen window, laid out and drawn.
 *
 * Each input is written to fuzzarch-current-<seed>.bin (a shared mapping)
 * before it is used. A watchdog thread stops a run that makes no progress
 * for 10 s ("HANG").
 *
 * Usage: fuzzarch <iterations> <seed>      fuzz
 *        fuzzarch -r <file>                 replay one input
 *        fuzzarch -s                        list the seeds
 *
 * The "add_on" field is always removed: with it, instantiate_object() loads
 * the add-on of any installed application, by design.
 */

#include <errno.h>
#include <math.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>

#include <map>
#include <string>
#include <vector>

#include <Alert.h>
#include <Application.h>
#include <Archivable.h>
#include <Bitmap.h>
#include <Box.h>
#include <Button.h>
#include <CardView.h>
#include <ChannelSlider.h>
#include <CheckBox.h>
#include <ColorControl.h>
#include <Dragger.h>
#include <GridView.h>
#include <GroupView.h>
#include <ListView.h>
#include <Menu.h>
#include <MenuBar.h>
#include <MenuField.h>
#include <MenuItem.h>
#include <Message.h>
#include <OS.h>
#include <OutlineListView.h>
#include <Picture.h>
#include <PictureButton.h>
#include <PopUpMenu.h>
#include <RadioButton.h>
#include <ScrollView.h>
#include <Shape.h>
#include <Slider.h>
#include <SpaceLayoutItem.h>
#include <SplitView.h>
#include <StatusBar.h>
#include <String.h>
#include <StringView.h>
#include <TabView.h>
#include <TextControl.h>
#include <TextView.h>
#include <Window.h>


static const size_t kMaxInput = 1024 * 1024;

static uint32 sState;
static long sIteration;
static volatile long sProgress;
static uint8* sCurrent;		// shared mapping: uint32 size, then the input
static const char* sSeedText = "1";
static BWindow* sWindow;
static thread_id sMainThread;

// every class in libbe with an Instantiate() function, except BApplication
// and BArchivable (whose Instantiate() calls debugger())
static const char* kClasses[] = {
	"BAbstractSpinner", "BAlert", "BBitmap", "BBox",
	"BButton", "BCardLayout", "BCardView", "BChannelSlider", "BCheckBox",
	"BCollator", "BColorControl", "BColorMenuItem", "BControl", "BCursor",
	"BDecimalSpinner", "BDragger", "BGridLayout", "BGridView",
	"BGroupLayout", "BGroupView", "BHandler", "BListView", "BLooper",
	"BMenu", "BMenuBar", "BMenuField", "BMenuItem", "BNotification",
	"BOutlineListView", "BPicture", "BPictureButton", "BPopUpMenu",
	"BRadioButton", "BScrollBar", "BScrollView", "BSeparatorItem",
	"BSeparatorView", "BShape", "BShelf", "BSlider", "BSpaceLayoutItem",
	"BSpinner", "BSplitLayout", "BSplitView", "BStatusBar", "BStringItem",
	"BStringView", "BTab", "BTabView", "BTextControl", "BTextToolTip",
	"BTextView", "BUrl", "BView", "BViewLayoutItem", "BWindow",
	"BMenuField::LabelLayoutItem", "BMenuField::MenuBarLayoutItem",
	"BTextControl::LabelLayoutItem", "BTextControl::TextViewLayoutItem",
	"BAbstractSpinner::LabelLayoutItem",
	"BAbstractSpinner::TextViewLayoutItem", "_BMCMenuBar_",
	"BPrivate::_BTextInput_", "TAlertView",
};
static const int kClassCount = sizeof(kClasses) / sizeof(kClasses[0]);

// found broken, not used after instantiation (see README): BAlert(BMessage*)
// leaves fTextView NULL without a "_tv_" child, BTextToolTip(BMessage*) leaves
// fTextView uninitialized, BCollator(BMessage*) leaves fICUCollator NULL without
// "loc:collator" and ignores the ICU error with it
static bool
known_broken(const char* className)
{
	return strcmp(className, "BAlert") == 0
		|| strcmp(className, "BTextToolTip") == 0
		|| strcmp(className, "BCollator") == 0
		// the layout items of a control, with no control when alone
		|| strstr(className, "::LabelLayoutItem") != NULL
		|| strstr(className, "::TextViewLayoutItem") != NULL
		|| strstr(className, "::MenuBarLayoutItem") != NULL
		// a view's layout item, with no view when the token is bad; shelves
		// keep only views, so they never use a layout item alone
		|| strcmp(className, "BViewLayoutItem") == 0;
}

struct Seed {
	std::string	name;
	BMessage	archive;
};
static std::vector<Seed*> sSeeds;
static std::vector<std::string> sFieldNames;
static std::map<std::string, long> sInstantiated;
static std::map<std::string, long> sTried;


static uint32
rnd()
{
	// xorshift32, so runs are repeatable from the seed
	sState ^= sState << 13;
	sState ^= sState >> 17;
	sState ^= sState << 5;
	return sState;
}


// #pragma mark - seeds


static void
collect_names(const BMessage& message, int depth)
{
	char* name;
	type_code type;
	int32 count;
	for (int32 i = 0; message.GetInfo(B_ANY_TYPE, i, &name, &type, &count)
			== B_OK; i++) {
		bool known = false;
		for (size_t j = 0; j < sFieldNames.size(); j++) {
			if (sFieldNames[j] == name) {
				known = true;
				break;
			}
		}
		if (!known)
			sFieldNames.push_back(name);
		if (type == B_MESSAGE_TYPE && depth < 8) {
			for (int32 j = 0; j < count; j++) {
				BMessage nested;
				if (message.FindMessage(name, j, &nested) == B_OK)
					collect_names(nested, depth + 1);
			}
		}
	}
}


static void
add_seed(const char* name, BArchivable* object)
{
	if (object == NULL)
		return;
	if (getenv("FUZZARCH_VERBOSE") != NULL)
		printf("seed %s\n", name);
	Seed* seed = new Seed;
	seed->name = name;
	if (object->Archive(&seed->archive, true) != B_OK) {
		delete seed;
		return;
	}
	seed->archive.RemoveName("add_on");
	sSeeds.push_back(seed);
}


static void
step(const char* what)
{
	if (getenv("FUZZARCH_VERBOSE") != NULL)
		printf("  %s\n", what);
}


static void
add_view_seed(const char* name, BView* view)
{
	// some views archive more once attached and laid out
	sWindow->Lock();
	step("attach");
	sWindow->AddChild(view);
	step("resize");
	view->ResizeToPreferred();
	add_seed(name, view);
	step("remove");
	view->RemoveSelf();
	step("delete");
	delete view;
	sWindow->Unlock();
	step("done");
}


static BMessage*
item_message(int32 i)
{
	BMessage* message = new BMessage('fz00' + i);
	message->AddInt32("index", i);
	message->AddString("text", "item");
	return message;
}


static BMenu*
make_menu(const char* name, int depth)
{
	BMenu* menu = new BMenu(name);
	menu->AddItem(new BMenuItem("first", item_message(1), 'F'));
	menu->AddSeparatorItem();
	BMenuItem* marked = new BMenuItem("marked", item_message(2));
	marked->SetMarked(true);
	menu->AddItem(marked);
	if (depth < 2)
		menu->AddItem(make_menu("sub", depth + 1));
	return menu;
}


static void
make_seeds()
{
	// every class from an archive with only its name, archived again
	for (int i = 0; i < kClassCount; i++) {
		BMessage minimal(B_ARCHIVED_OBJECT);
		minimal.AddString("class", kClasses[i]);
		if (getenv("FUZZARCH_VERBOSE") != NULL)
			printf("instantiating %s\n", kClasses[i]);
		BArchivable* object = instantiate_object(&minimal);
		if (object == NULL)
			continue;
		if (known_broken(kClasses[i])) {
			Seed* seed = new Seed;
			seed->name = kClasses[i];
			seed->archive = minimal;
			sSeeds.push_back(seed);
			BLooper* broken = dynamic_cast<BLooper*>(object);
			if (broken != NULL && broken->Lock())
				broken->Quit();
			continue;
		}
		BView* view = dynamic_cast<BView*>(object);
		BLooper* looper = dynamic_cast<BLooper*>(object);
		if (view != NULL)
			add_view_seed(kClasses[i], view);
		else {
			add_seed(kClasses[i], object);
			if (looper != NULL) {
				looper->Lock();
				looper->Quit();
			} else
				delete object;
		}
	}

	// richer objects
	BRect frame(0, 0, 200, 100);

	BTextView* textView = new BTextView(frame, "text", frame,
		B_FOLLOW_ALL, B_WILL_DRAW);
	textView->SetStylable(true);
	textView->SetText("Some text\nwith two lines and runs");
	BFont font(be_bold_font);
	rgb_color red = {255, 0, 0, 255};
	textView->SetFontAndColor(5, 9, &font, B_FONT_ALL, &red);
	add_view_seed("BTextView+runs", textView);

	BListView* list = new BListView(frame, "list",
		B_MULTIPLE_SELECTION_LIST);
	for (int i = 0; i < 5; i++)
		list->AddItem(new BStringItem("item"));
	list->Select(1, 3);
	add_view_seed("BListView+items", list);

	BOutlineListView* outline = new BOutlineListView(frame, "outline");
	BStringItem* super = new BStringItem("super");
	outline->AddItem(super);
	outline->AddUnder(new BStringItem("under", 1), super);
	outline->AddUnder(new BStringItem("under2", 1), super);
	outline->AddItem(new BStringItem("last"));
	add_view_seed("BOutlineListView+items", outline);

	BMenuBar* bar = new BMenuBar(frame, "bar");
	bar->AddItem(make_menu("menu", 0));
	add_view_seed("BMenuBar+menus", bar);
	add_seed("BMenu+items", make_menu("menu", 0));

	BPopUpMenu* popUp = new BPopUpMenu("popup");
	popUp->AddItem(new BMenuItem("a", item_message(3)));
	popUp->AddItem(new BMenuItem("b", item_message(4)));
	add_view_seed("BMenuField+popup",
		new BMenuField(frame, "field", "label", popUp));

	BTabView* tabs = new BTabView(frame, "tabs");
	tabs->AddTab(new BStringView(frame, "s1", "first"));
	tabs->AddTab(new BButton(frame, "b1", "second", item_message(5)));
	add_view_seed("BTabView+tabs", tabs);

	BBitmap* bitmap = new BBitmap(BRect(0, 0, 15, 15), B_RGBA32);
	memset(bitmap->Bits(), 0x5a, bitmap->BitsLength());
	add_seed("BBitmap+data", bitmap);
	delete bitmap;

	BBitmap* cmap = new BBitmap(BRect(0, 0, 7, 3), B_CMAP8);
	memset(cmap->Bits(), 3, cmap->BitsLength());
	add_seed("BBitmap+cmap8", cmap);
	delete cmap;

	BShape shape;
	shape.MoveTo(BPoint(0, 0));
	shape.LineTo(BPoint(10, 10));
	BPoint bezier[3] = {BPoint(1, 2), BPoint(3, 4), BPoint(5, 6)};
	shape.BezierTo(bezier);
	shape.Close();
	add_seed("BShape+path", &shape);

	BView* drawer = new BView(frame, "drawer", B_FOLLOW_NONE, B_WILL_DRAW);
	sWindow->Lock();
	sWindow->AddChild(drawer);
	drawer->BeginPicture(new BPicture);
	drawer->StrokeLine(BPoint(0, 0), BPoint(20, 20));
	drawer->FillRect(BRect(2, 2, 8, 8));
	drawer->DrawString("picture", BPoint(5, 15));
	drawer->StrokeShape(&shape);
	BPicture* picture = drawer->EndPicture();
	drawer->BeginPicture(new BPicture);
	drawer->FillEllipse(BRect(0, 0, 10, 10));
	BPicture* picture2 = drawer->EndPicture();
	drawer->RemoveSelf();
	sWindow->Unlock();
	delete drawer;
	add_seed("BPicture+drawing", picture);
	add_view_seed("BPictureButton+pictures", new BPictureButton(frame,
		"pb", picture, picture2, item_message(6)));
	delete picture;
	delete picture2;

	BBox* box = new BBox(frame, "box");
	box->SetLabel("label");
	box->AddChild(new BCheckBox(BRect(5, 15, 100, 30), "c", "check",
		item_message(7)));
	add_view_seed("BBox+child", box);

	add_view_seed("BScrollView+text", new BScrollView("scroll",
		new BTextView(frame, "t", frame, B_FOLLOW_ALL), B_FOLLOW_ALL, 0,
		true, true));

	BSlider* slider = new BSlider(frame, "slider", "label", item_message(8),
		0, 100);
	slider->SetHashMarks(B_HASH_MARKS_BOTH);
	slider->SetHashMarkCount(5);
	slider->SetLimitLabels("min", "max");
	add_view_seed("BSlider+marks", slider);

	BChannelSlider* channels = new BChannelSlider(frame, "channels",
		"label", item_message(9), 4);
	add_view_seed("BChannelSlider+4", channels);

	BStatusBar* status = new BStatusBar(frame, "status", "label", "trail");
	status->SetMaxValue(50);
	status->Update(20, "text", "trailing");
	add_view_seed("BStatusBar+value", status);

	add_view_seed("BColorControl", new BColorControl(BPoint(0, 0),
		B_CELLS_32x8, 8, "color", item_message(10)));
	add_view_seed("BTextControl", new BTextControl(frame, "tc", "label",
		"text", item_message(11)));

	BGroupView* group = new BGroupView(B_VERTICAL);
	group->AddChild(new BButton("b", "button", item_message(12)));
	group->GroupLayout()->AddItem(BSpaceLayoutItem::CreateGlue());
	group->AddChild(new BStringView("s", "string"));
	add_view_seed("BGroupView+items", group);

	BGridView* grid = new BGridView();
	grid->GridLayout()->AddView(new BButton("g", "grid", NULL), 1, 2, 2, 1);
	add_view_seed("BGridView+item", grid);

	BSplitView* split = new BSplitView(B_HORIZONTAL);
	split->AddChild(new BStringView("l", "left"));
	split->AddChild(new BStringView("r", "right"));
	add_view_seed("BSplitView+two", split);

	BCardView* cards = new BCardView();
	cards->AddChild(new BStringView("c1", "card1"));
	cards->AddChild(new BStringView("c2", "card2"));
	add_view_seed("BCardView+two", cards);

	BView* target = new BView(frame, "target", B_FOLLOW_NONE, B_WILL_DRAW);
	BDragger* dragger = new BDragger(BRect(0, 0, 7, 7), target);
	target->AddChild(dragger);
	add_view_seed("BView+BDragger", target);

	for (size_t i = 0; i < sSeeds.size(); i++)
		collect_names(sSeeds[i]->archive, 0);
}


// #pragma mark - mutations


static void
interesting_value(type_code type, std::string& data)
{
	switch (type) {
		case B_INT32_TYPE:
		case B_UINT32_TYPE:
		{
			static const int32 kValues[] = {0, -1, 1, 0x7fffffff,
				(int32)0x80000000, 0x10000, 0x7fff, 0x40000000, 255, 256};
			int32 value = kValues[rnd() % 10];
			if (rnd() % 4 == 0)
				value = rnd();
			data.assign((const char*)&value, sizeof(value));
			return;
		}
		case B_INT64_TYPE:
		case B_UINT64_TYPE:
		case B_SIZE_T_TYPE:
		case B_SSIZE_T_TYPE:
		{
			static const int64 kValues[] = {0, -1, 1, INT64_MAX, INT64_MIN,
				0x100000000LL, 0x7fffffff};
			int64 value = kValues[rnd() % 7];
			data.assign((const char*)&value, sizeof(value));
			return;
		}
		case B_INT16_TYPE:
		case B_UINT16_TYPE:
		{
			static const int16 kValues[] = {0, -1, 1, 0x7fff,
				(int16)0x8000};
			int16 value = kValues[rnd() % 5];
			data.assign((const char*)&value, sizeof(value));
			return;
		}
		case B_INT8_TYPE:
		case B_UINT8_TYPE:
		case B_BOOL_TYPE:
		{
			static const int8 kValues[] = {0, -1, 1, 2, 0x7f};
			int8 value = kValues[rnd() % 5];
			data.assign((const char*)&value, sizeof(value));
			return;
		}
		case B_FLOAT_TYPE:
		case B_RECT_TYPE:
		case B_POINT_TYPE:
		case B_SIZE_TYPE:
		{
			static const float kValues[] = {0, -1, 1, 1e30f, -1e30f, NAN,
				INFINITY, -INFINITY, 1e-30f, 100000, -100000, 0.5f};
			int count = type == B_FLOAT_TYPE ? 1
				: type == B_RECT_TYPE ? 4 : 2;
			if (data.size() >= count * sizeof(float)) {
				int which = rnd() % count;
				float value = kValues[rnd() % 12];
				memcpy(&data[which * sizeof(float)], &value, sizeof(value));
			} else {
				float values[4];
				for (int i = 0; i < count; i++)
					values[i] = kValues[rnd() % 12];
				data.assign((const char*)values, count * sizeof(float));
			}
			return;
		}
		case B_DOUBLE_TYPE:
		{
			static const double kValues[] = {0, -1, 1e300, -1e300, NAN,
				INFINITY};
			double value = kValues[rnd() % 6];
			data.assign((const char*)&value, sizeof(value));
			return;
		}
		case B_STRING_TYPE:
		{
			switch (rnd() % 6) {
				case 0: data.assign("", 1); break;
				case 1: data.assign(5000, 'A'); data += '\0'; break;
				case 2: data.assign("\xff\xfe\xc0\x80\xe2\x82", 7); break;
				case 3: data.assign("%s%n%x", 7); break;
				case 4:
					data.assign(kClasses[rnd() % kClassCount]);
					data += '\0';
					break;
				default:
					data.assign("BPrivate::", 10);
					data += kClasses[rnd() % kClassCount];
					data += '\0';
			}
			return;
		}
		default:
			break;
	}

	// raw data: bytes changed or extreme sizes
	switch (rnd() % 4) {
		case 0: data.clear(); break;
		case 1: data.resize(data.size() / 2); break;
		case 2: data.resize(data.size() + 1 + rnd() % 64, (char)rnd()); break;
		default:
			if (data.size() >= 4) {
				size_t offset = (rnd() % (data.size() - 3)) & ~3;
				int32 value = rnd() % 2 ? -1 : 0x7fffffff;
				memcpy(&data[offset], &value, sizeof(value));
			}
	}
}


static void mutate_message(const BMessage& from, BMessage& to, int depth,
	uint32 rate);


static void
mutate_item(type_code& type, std::string& data, int depth, uint32 rate)
{
	if (type == B_MESSAGE_TYPE && depth < 6 && rnd() % 2 == 0) {
		BMessage nested;
		if (nested.Unflatten(data.data(), data.size()) == B_OK) {
			BMessage mutated;
			mutate_message(nested, mutated, depth + 1, rate);
			ssize_t size = mutated.FlattenedSize();
			if (size > 0) {
				data.resize(size);
				mutated.Flatten(&data[0], size);
			}
			return;
		}
	}

	switch (rnd() % 8) {
		case 0:
		case 1:
		case 2:
			interesting_value(type, data);
			break;
		case 3:
			// another type with the same data
		{
			static const type_code kTypes[] = {B_INT32_TYPE, B_FLOAT_TYPE,
				B_RECT_TYPE, B_STRING_TYPE, B_MESSAGE_TYPE, B_RAW_TYPE,
				B_BOOL_TYPE, B_INT64_TYPE, B_POINT_TYPE, B_RGB_COLOR_TYPE,
				B_POINTER_TYPE};
			type = kTypes[rnd() % (sizeof(kTypes) / sizeof(kTypes[0]))];
			break;
		}
		default:
			// a few bytes flipped
			for (int i = 1 + rnd() % 3; i > 0 && !data.empty(); i--)
				data[rnd() % data.size()] ^= 1 << (rnd() % 8);
	}
}


static void
mutate_message(const BMessage& from, BMessage& to, int depth, uint32 rate)
{
	// rate: one change in about <rate> items
	to.what = from.what;
	if (rnd() % (rate * 4) == 0)
		to.what = rnd();

	char* name;
	type_code type;
	int32 count;
	for (int32 i = 0; from.GetInfo(B_ANY_TYPE, i, &name, &type, &count)
			== B_OK; i++) {
		if (strcmp(name, "add_on") == 0 || rnd() % (rate * 3) == 0)
			continue;
		bool fixedSize = true;
		from.GetInfo(name, &type, &count, &fixedSize);

		std::string fieldName = name;
		if (rnd() % (rate * 8) == 0)
			fieldName = sFieldNames[rnd() % sFieldNames.size()];

		for (int32 j = 0; j < count; j++) {
			const void* data;
			ssize_t size;
			if (from.FindData(name, type, j, &data, &size) != B_OK)
				continue;
			int copies = 1;
			if (rnd() % (rate * 2) == 0)
				copies = rnd() % 3;
			type_code itemType = type;
			std::string item((const char*)data, size);
			if (rnd() % rate == 0)
				mutate_item(itemType, item, depth, rate);
			bool itemFixed = fixedSize && item.size() == (size_t)size
				&& itemType == type && rnd() % 16 != 0;
			for (int c = 0; c < copies; c++) {
				to.AddData(fieldName.c_str(), itemType, item.data(),
					item.size(), itemFixed);
			}
		}
	}

	// sometimes a new field with a name these archives use
	if (rnd() % rate == 0) {
		static const type_code kTypes[] = {B_INT32_TYPE, B_FLOAT_TYPE,
			B_RECT_TYPE, B_STRING_TYPE, B_BOOL_TYPE, B_INT64_TYPE,
			B_POINT_TYPE, B_RGB_COLOR_TYPE, B_RAW_TYPE, B_MESSAGE_TYPE};
		type_code newType = kTypes[rnd() % 10];
		std::string data;
		if (newType == B_MESSAGE_TYPE) {
			const BMessage& source
				= sSeeds[rnd() % sSeeds.size()]->archive;
			BMessage nested;
			mutate_message(source, nested, depth + 1, rate);
			ssize_t size = nested.FlattenedSize();
			data.resize(size > 0 ? size : 0);
			if (size > 0)
				nested.Flatten(&data[0], size);
		} else
			interesting_value(newType, data);
		to.AddData(sFieldNames[rnd() % sFieldNames.size()].c_str(),
			newType, data.data(), data.size(), false);
	}
}


// #pragma mark - using an object


static void
use_object(BArchivable* object, const char* className)
{
	if (object == NULL)
		return;
	sInstantiated[className]++;
	if (known_broken(className)) {
		BLooper* looper = dynamic_cast<BLooper*>(object);
		if (looper != NULL && looper->Lock())
			looper->Quit();
		return;
			// a BTextToolTip is leaked, as a shelf does
	}

	BMessage again;
	object->Archive(&again, true);
	sProgress++;

	BView* view = dynamic_cast<BView*>(object);
	BWindow* window = dynamic_cast<BWindow*>(object);
	BLooper* looper = dynamic_cast<BLooper*>(object);
	BBitmap* bitmap = dynamic_cast<BBitmap*>(object);
	BPicture* picture = dynamic_cast<BPicture*>(object);
	BShape* shape = dynamic_cast<BShape*>(object);
	BLayoutItem* layoutItem = dynamic_cast<BLayoutItem*>(object);

	if (view != NULL) {
		if (sWindow->Lock()) {
			sWindow->AddChild(view);
			view->MinSize();
			view->MaxSize();
			view->PreferredSize();
			view->ResizeToPreferred();
			if (view->Bounds().Width() > 4000
				|| view->Bounds().Height() > 4000) {
				view->ResizeTo(400, 400);
			}
			sWindow->Layout(true);
			view->Invalidate();
			view->Draw(view->Bounds());
			view->DrawAfterChildren(view->Bounds());
			view->Sync();
			view->RemoveSelf();
			sWindow->Unlock();
		}
		delete view;
	} else if (window != NULL || looper != NULL) {
		BLooper* target = window != NULL ? window : looper;
		if (target->Lock())
			target->Quit();
	} else if (bitmap != NULL) {
		// overlay bitmaps have to be locked before their bits are read
		if (bitmap->IsValid() && bitmap->LockBits() == B_OK) {
			const uint8* bits = (const uint8*)bitmap->Bits();
			uint32 sum = 0;
			for (int32 i = 0; i < (int32)bitmap->BitsLength(); i += 61)
				sum += bits[i];
			sProgress += sum & 1;
			bitmap->UnlockBits();
		}
		delete bitmap;
	} else if (picture != NULL) {
		if (sWindow->Lock()) {
			BView* canvas = sWindow->ChildAt(0);
			canvas->DrawPicture(picture, BPoint(10, 10));
			canvas->Sync();
			sWindow->Unlock();
		}
		delete picture;
	} else if (shape != NULL) {
		shape->Bounds();
		if (sWindow->Lock()) {
			BView* canvas = sWindow->ChildAt(0);
			canvas->StrokeShape(shape);
			canvas->FillShape(shape);
			canvas->Sync();
			sWindow->Unlock();
		}
		delete shape;
	} else if (layoutItem != NULL) {
		layoutItem->MinSize();
		layoutItem->MaxSize();
		layoutItem->PreferredSize();
		delete layoutItem;
	} else
		delete object;
}


static void
record_input(const BMessage& message)
{
	ssize_t size = message.FlattenedSize();
	if (size <= 0 || (size_t)size > kMaxInput)
		size = 0;
	uint32 size32 = size;
	memcpy(sCurrent, &size32, sizeof(size32));
	if (size > 0)
		message.Flatten((char*)sCurrent + sizeof(size32), size);
}


static void
instantiate_one(const char* flat, size_t size)
{
	// unflattened as a receiver would, from a copy exactly as large
	char* copy = (char*)malloc(size > 0 ? size : 1);
	memcpy(copy, flat, size);
	BMessage archive;
	if (archive.Unflatten(copy, size) == B_OK) {
		archive.RemoveName("add_on");
		const char* className;
		if (archive.FindString("class", &className) != B_OK
			|| className == NULL)
			className = "?";
		std::string name = className;
		sTried[name]++;
		try {
			use_object(instantiate_object(&archive), name.c_str());
		} catch (...) {
		}
	}
	free(copy);
}


// #pragma mark - crashes and hangs


static void
print_address(const char* what, addr_t address)
{
	char text[300];
	image_info info;
	int32 cookie = 0;
	while (get_next_image_info(B_CURRENT_TEAM, &cookie, &info) == B_OK) {
		addr_t start = (addr_t)info.text;
		if (address >= start && address < start + info.text_size) {
			int length = snprintf(text, sizeof(text), "  %s %#lx = %s + %#lx\n",
				what, (unsigned long)address, info.name,
				(unsigned long)(address - start));
			write(STDOUT_FILENO, text, length);
			return;
		}
	}
	int length = snprintf(text, sizeof(text), "  %s %#lx\n", what,
		(unsigned long)address);
	write(STDOUT_FILENO, text, length);
}


static void
crash_handler(int signal, siginfo_t* info, void* contextPointer)
{
	char text[200];
	int length = snprintf(text, sizeof(text), "CRASH: signal %d (address %p) "
		"at iteration %ld, seed %s; input in fuzzarch-current-%s.bin\n",
		signal, info != NULL ? info->si_addr : NULL, sIteration, sSeedText,
		sSeedText);
	write(STDOUT_FILENO, text, length);
	if (info != NULL) {
		// which area holds the faulting address, and how it is mapped
		area_info faultArea;
		area_id faultId = area_for(info->si_addr);
		if (faultId >= 0 && get_area_info(faultId, &faultArea) == B_OK) {
			length = snprintf(text, sizeof(text), "  fault area %ld \"%s\" "
				"at %p, size %#lx, protection %#lx\n", (long)faultId,
				faultArea.name, faultArea.address,
				(unsigned long)faultArea.size,
				(unsigned long)faultArea.protection);
		} else {
			length = snprintf(text, sizeof(text),
				"  fault address in no area\n");
		}
		write(STDOUT_FILENO, text, length);
	}

	ucontext_t* context = (ucontext_t*)contextPointer;
#if defined(__x86_64__)
	addr_t pc = context->uc_mcontext.rip;
	addr_t* frame = (addr_t*)context->uc_mcontext.rbp;
#elif defined(__i386__)
	addr_t pc = context->uc_mcontext.eip;
	addr_t* frame = (addr_t*)context->uc_mcontext.ebp;
#else
	addr_t pc = 0;
	addr_t* frame = NULL;
#endif
	print_address("pc", pc);
	for (int i = 0; i < 24 && frame != NULL
			&& ((addr_t)frame & (sizeof(addr_t) - 1)) == 0; i++) {
		area_info areaInfo;
		if (get_area_info(area_for(frame), &areaInfo) != B_OK)
			break;
		addr_t* next = (addr_t*)frame[0];
		print_address("ret", frame[1]);
		if (next <= frame)
			break;
		frame = next;
	}
	_exit(2);
}


static void
install_crash_handler()
{
	struct sigaction action;
	memset(&action, 0, sizeof(action));
	action.sa_sigaction = crash_handler;
	action.sa_flags = SA_SIGINFO | SA_ONSTACK;
	sigaction(SIGSEGV, &action, NULL);
	sigaction(SIGBUS, &action, NULL);
	sigaction(SIGILL, &action, NULL);
	sigaction(SIGFPE, &action, NULL);
	sigaction(SIGABRT, &action, NULL);
	sigaction(SIGUSR1, &action, NULL);
		// from the watchdog: where the main thread hangs
}


static status_t
watchdog(void*)
{
	long last = -1;
	while (true) {
		snooze(10000000);
		if (sProgress == last) {
			printf("HANG: no progress for 10 s at iteration %ld, seed %s; "
				"input in fuzzarch-current-%s.bin\n", sIteration, sSeedText,
				sSeedText);
			fflush(stdout);
			send_signal(sMainThread, SIGUSR1);
			snooze(2000000);
			_exit(3);
		}
		last = sProgress;
	}
	return B_OK;
}


static int
run(int argc, char** argv)
{

	image_info info;
	int32 cookie = 0;
	while (get_next_image_info(B_CURRENT_TEAM, &cookie, &info) == B_OK) {
		if (strstr(info.name, "libbe") != NULL)
			printf("libbe: %s\n", info.name);
	}

	if (argc == 3 && strcmp(argv[1], "-r") == 0) {
		FILE* file = fopen(argv[2], "rb");
		if (file == NULL)
			return 1;
		static char buffer[kMaxInput + 4];
		size_t size = fread(buffer, 1, sizeof(buffer), file);
		fclose(file);
		uint32 size32 = 0;
		if (size >= 4)
			memcpy(&size32, buffer, 4);
		if (size32 > size - 4)
			size32 = size - 4;
		printf("replaying %u bytes\n", (unsigned)size32);
		sCurrent = (uint8*)malloc(kMaxInput + 4);
		instantiate_one(buffer + 4, size32);
		printf("replay: no crash\n");
		sWindow->Lock();
		sWindow->Quit();
		return 0;
	}

	if (getenv("FUZZARCH_NO_WATCHDOG") == NULL) {
		resume_thread(spawn_thread(watchdog, "watchdog", B_LOW_PRIORITY,
			NULL));
	}
	make_seeds();
	if (argc == 2 && strcmp(argv[1], "-s") == 0) {
		for (size_t i = 0; i < sSeeds.size(); i++) {
			printf("%-32s %ld bytes\n", sSeeds[i]->name.c_str(),
				(long)sSeeds[i]->archive.FlattenedSize());
		}
		printf("%zu seeds, %zu field names\n", sSeeds.size(),
			sFieldNames.size());
		sWindow->Lock();
		sWindow->Quit();
		return 0;
	}
	if (argc != 3) {
		fprintf(stderr, "usage: %s <iterations> <seed> | -r <file> | -s\n",
			argv[0]);
		return 1;
	}

	long iterations = atol(argv[1]);
	sSeedText = argv[2];
	sState = strtoul(argv[2], NULL, 0) * 2654435761u + 1;

	char path[64];
	snprintf(path, sizeof(path), "fuzzarch-current-%s.bin", sSeedText);
	FILE* file = fopen(path, "w+b");
	if (file == NULL || ftruncate(fileno(file), kMaxInput + 4) != 0)
		return 1;
	sCurrent = (uint8*)mmap(NULL, kMaxInput + 4, PROT_READ | PROT_WRITE,
		MAP_SHARED, fileno(file), 0);
	if (sCurrent == MAP_FAILED)
		return 1;


	// the app_server's read-only memory (ui colors) is the first server
	// mapping, at 0x60000000; an input that unmaps it is stopped at once
	area_id readOnlyArea = area_for((void*)0x60000000);
	printf("read-only memory area %ld\n", (long)readOnlyArea);
	bigtime_t start = system_time();
	long unchanged = 0;
	for (sIteration = 0; sIteration < iterations; sIteration++) {
		sProgress++;
		const Seed* seed = sSeeds[rnd() % sSeeds.size()];
		BMessage mutated;
		if (rnd() % 16 == 0) {
			unchanged++;
			mutated = seed->archive;
		} else {
			static const uint32 kRates[] = {2, 4, 8, 16};
			mutate_message(seed->archive, mutated, 0, kRates[rnd() % 4]);
		}
		record_input(mutated);
		uint32 size;
		memcpy(&size, sCurrent, sizeof(size));
		instantiate_one((const char*)sCurrent + 4, size);
		area_info readOnlyInfo;
		if (readOnlyArea >= 0
			&& get_area_info(readOnlyArea, &readOnlyInfo) != B_OK) {
			printf("READ-ONLY MEMORY GONE at iteration %ld, seed %s; "
				"input in fuzzarch-current-%s.bin\n", sIteration, sSeedText,
				sSeedText);
			fflush(stdout);
			_exit(3);
		}
	}

	long tried = 0, made = 0;
	for (std::map<std::string, long>::iterator it = sTried.begin();
			it != sTried.end(); it++) {
		tried += it->second;
		made += sInstantiated[it->first];
	}
	printf("fuzzarch: %ld iterations (%ld unchanged), seed %s, %.1f s, "
		"%ld unflattened, %ld instantiated, no crash\n", iterations,
		unchanged, sSeedText, (system_time() - start) / 1000000.0, tried,
		made);
	for (std::map<std::string, long>::iterator it = sTried.begin();
			it != sTried.end(); it++) {
		if (it->second >= iterations / 1000) {
			printf("  %-36s %7ld tried %7ld made\n", it->first.c_str(),
				it->second, sInstantiated[it->first]);
		}
	}

	sWindow->Lock();
	sWindow->Quit();
	return 0;
}


static int sArgc;
static char** sArgv;
static int sExitCode;
static volatile bool sFuzzDone;


// A fuzzed object (a control whose message is B_QUIT_REQUESTED, aimed at
// the application) can ask the application to quit; a shelf's host would
// quit too, which any team can make it do anyway. The fuzzing thread would
// then run on while the main thread tears down the app_server connection
// (its read-only memory first: crashes in ui_color() that no input
// replays). So only the fuzzing thread ends the application.
class FuzzApplication : public BApplication {
public:
	FuzzApplication(const char* signature)
		:
		BApplication(signature)
	{
	}

	virtual bool QuitRequested()
	{
		return sFuzzDone;
	}
};


static status_t
run_thread(void*)
{
	sMainThread = find_thread(NULL);

	// the crash handler needs a stack of its own to report a stack overflow
	static char sAltStack[256 * 1024];
	stack_t altStack;
	altStack.ss_sp = sAltStack;
	altStack.ss_size = sizeof(sAltStack);
	altStack.ss_flags = 0;
	sigaltstack(&altStack, NULL);
	sExitCode = run(sArgc, sArgv);
	sFuzzDone = true;
	be_app->PostMessage(B_QUIT_REQUESTED);
	return B_OK;
}


int
main(int argc, char** argv)
{
	setvbuf(stdout, NULL, _IOLBF, 0);
	install_crash_handler();

	// the fuzzing runs in its own thread while the application runs, as
	// in an application with a shelf
	FuzzApplication app("application/x-vnd.test-fuzzarch");
	sWindow = new BWindow(BRect(-3000, -3000, -2200, -2400), "fuzzarch",
		B_NO_BORDER_WINDOW_LOOK, B_NORMAL_WINDOW_FEEL, B_AVOID_FOCUS);
	sWindow->AddChild(new BView(BRect(0, 0, 100, 100), "canvas",
		B_FOLLOW_NONE, B_WILL_DRAW));
	sWindow->Show();

	sArgc = argc;
	sArgv = argv;
	resume_thread(spawn_thread(run_thread, "fuzz", B_NORMAL_PRIORITY,
		NULL));
	app.Run();
	return sExitCode;
}
