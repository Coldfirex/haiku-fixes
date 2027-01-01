#include <File.h>
#include <Message.h>
int main() { BMessage m('ntst'); m.AddString("server", "127.0.0.1"); m.AddInt32("default server", 0); m.AddBool("synchronize at boot", true); m.AddBool("try all servers", false);
	BFile f("/boot/home/config/settings/networktime settings", B_WRITE_ONLY | B_CREATE_FILE | B_ERASE_FILE); return m.Flatten(&f) != B_OK; }
