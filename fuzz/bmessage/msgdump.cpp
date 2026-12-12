/*
 * msgdump: unflatten a fuzzmsg input file (uint32 size, then the message) and
 * print the field table as BMessage stores it.
 * Usage: msgdump <file>
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include <Message.h>
#include <MessagePrivate.h>


int
main(int argc, char** argv)
{
	if (argc != 2)
		return 1;
	FILE* file = fopen(argv[1], "rb");
	if (file == NULL)
		return 1;
	uint32 size;
	if (fread(&size, sizeof(size), 1, file) != 1)
		return 1;
	char* buffer = (char*)malloc(size);
	if (fread(buffer, 1, size, file) != size)
		return 1;
	fclose(file);

	BMessage message;
	status_t status = message.Unflatten(buffer, size);
	printf("unflatten: %s\n", strerror(status));
	if (status != B_OK)
		return 0;

	BMessage::Private messagePrivate(message);
	BMessage::message_header* header = messagePrivate.GetMessageHeader();
	BMessage::field_header* fields = messagePrivate.GetMessageFields();
	uint8* data = messagePrivate.GetMessageData();
	printf("flags %#" B_PRIx32 ", %" B_PRIu32 " fields, data_size %" B_PRIu32
		"\n", header->flags, header->field_count, header->data_size);
	for (uint32 i = 0; i < header->field_count; i++) {
		BMessage::field_header& field = fields[i];
		printf("  %2" B_PRIu32 ": offset %5" B_PRIu32 " end %5" B_PRIu32
			" name_length %3u data_size %5" B_PRIu32 " count %3" B_PRIu32
			" flags %#x next %3" B_PRId32 " type %.4s name '%s'\n", i,
			field.offset, field.offset + field.name_length + field.data_size,
			field.name_length, field.data_size, field.count, field.flags,
			field.next_field, (const char*)&field.type,
			(const char*)data + field.offset);
	}
	return 0;
}
