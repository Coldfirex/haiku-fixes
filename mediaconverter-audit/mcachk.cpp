/*
 * Copyright 2026, Alan Shearer.
 * Distributed under the terms of the MIT License.
 *
 * mcachk: decode the first audio track of a file as float and print, per
 * channel, the peak, the RMS and the frequency estimated from zero crossings.
 * mcgen writes a 440 Hz sine with a peak of 8000/32768 = 0.244 on both
 * channels, so a correct encode/decode gives about 440 Hz and 0.244.
 *	mcachk <file>
 */
#include <math.h>
#include <stdio.h>
#include <string.h>

#include <Entry.h>
#include <MediaFile.h>
#include <MediaTrack.h>


int
main(int argc, char** argv)
{
	if (argc < 2) {
		fprintf(stderr, "usage: mcachk file\n");
		return 1;
	}
	entry_ref ref;
	if (get_ref_for_path(argv[1], &ref) != B_OK) {
		fprintf(stderr, "%s: not found\n", argv[1]);
		return 1;
	}
	BMediaFile file(&ref);
	if (file.InitCheck() != B_OK) {
		fprintf(stderr, "%s: %s\n", argv[1], strerror(file.InitCheck()));
		return 1;
	}
	for (int32 i = 0; i < file.CountTracks(); i++) {
		BMediaTrack* track = file.TrackAt(i);
		media_format format;
		format.Clear();
		format.type = B_MEDIA_RAW_AUDIO;
		format.u.raw_audio.format = media_raw_audio_format::B_AUDIO_FLOAT;
		if (track->DecodedFormat(&format) != B_OK
			|| format.type != B_MEDIA_RAW_AUDIO
			|| format.u.raw_audio.format
				!= media_raw_audio_format::B_AUDIO_FLOAT) {
			file.ReleaseTrack(track);
			continue;
		}
		int channels = format.u.raw_audio.channel_count;
		if (channels < 1 || channels > 8) {
			fprintf(stderr, "%d channels\n", channels);
			return 1;
		}
		float* buffer = new float[format.u.raw_audio.buffer_size / 4 + 16];
		double peak[8] = {}, sum[8] = {};
		int64 crossings[8] = {};
		int state[8] = {};
			// sign of the last sample beyond +-0.05: crossings are counted with
			// this hysteresis, so that the noise of lossy codecs near zero does
			// not count
		int64 frames = 0;
		int64 count;
		while (track->ReadFrames(buffer, &count) == B_OK) {
			for (int64 f = 0; f < count; f++) {
				for (int c = 0; c < channels; c++) {
					float s = buffer[f * channels + c];
					if (fabs(s) > peak[c])
						peak[c] = fabs(s);
					sum[c] += (double)s * s;
					int sign = s > 0.05 ? 1 : (s < -0.05 ? -1 : 0);
					if (sign != 0 && sign != state[c]) {
						if (state[c] != 0)
							crossings[c]++;
						state[c] = sign;
					}
				}
			}
			frames += count;
		}
		double seconds = frames / format.u.raw_audio.frame_rate;
		printf("%s: track %d, %" B_PRId64 " frames, %.3f s\n", argv[1],
			(int)i, frames, seconds);
		for (int c = 0; c < channels; c++) {
			printf("  ch%d: peak %.4f, rms %.4f, %.1f Hz\n", c, peak[c],
				frames > 0 ? sqrt(sum[c] / frames) : 0.0,
				seconds > 0 ? crossings[c] / 2.0 / seconds : 0.0);
		}
		delete[] buffer;
		file.ReleaseTrack(track);
		return 0;
	}
	fprintf(stderr, "%s: no audio track decodable as float\n", argv[1]);
	return 1;
}
