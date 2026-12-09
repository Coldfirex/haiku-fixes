template<typename Type>
static inline Type
silence()
{
	return 0;
}


template<>
inline uint8
silence<uint8>()
{
	// unsigned 8 bit samples are centered around 128
	return 128;
}


template<typename Type, typename BigType>
static void
convert(Type* inBuffer, Type* outBuffer, int32 inChannels, int32 outChannels,
	int64 frames)
{
	if (inChannels <= 0 || outChannels <= 0)
		return;

	for (int64 i = 0; i < frames; i++) {
		if (inChannels == 1) {
			// mono goes to every channel
			for (int32 c = 0; c < outChannels; c++)
				outBuffer[c] = inBuffer[0];
		} else if (outChannels == 1) {
			// mix all channels down to mono
			BigType sum = 0;
			for (int32 c = 0; c < inChannels; c++)
				sum += inBuffer[c];
			outBuffer[0] = (Type)(sum / inChannels);
		} else {
			// keep the channels both formats have, silence the others
			// TODO: mix the other channels (center, surround) into the
			// front channels when there are fewer output channels
			for (int32 c = 0; c < outChannels; c++) {
				outBuffer[c] = c < inChannels
					? inBuffer[c] : silence<Type>();
			}
		}
		inBuffer += inChannels;
		outBuffer += outChannels;
	}
}


