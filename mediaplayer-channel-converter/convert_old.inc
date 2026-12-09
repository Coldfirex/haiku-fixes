template<typename Type, typename BigType>
static void
convert(Type* inBuffer, Type* outBuffer, int32 inChannels, int32 outChannels,
	int32 frames)
{
	// TODO: more conversions!
	switch (inChannels) {
		case 0:
			break;
		case 1:
			switch (outChannels) {
				case 2:
					for (int32 i = 0; i < frames; i++) {
						*outBuffer++ = *inBuffer;
						*outBuffer++ = *inBuffer++;
					}
					break;
			}
			break;
		case 2:
			switch (outChannels) {
				case 1:
					for (int32 i = 0; i < frames; i++) {
						*outBuffer++
							= (Type)((BigType)inBuffer[0] + inBuffer[1]) / 2;
						inBuffer += 2;
					}
					break;
			}
			break;
		default:
			switch (outChannels) {
				case 2:
					for (int32 i = 0; i < frames; i++) {
						outBuffer[0] = inBuffer[0];
						outBuffer[1] = inBuffer[1];
						inBuffer += outChannels;
						outBuffer += 2;
					}
					break;
			}
			break;
	}
}


