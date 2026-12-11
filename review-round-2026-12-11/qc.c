// qc.c: what avformat_query_codec() answers for the muxers and audio codecs the ffmpeg add-on uses.
#include <stdio.h>
#include <libavformat/avformat.h>
#include <libavcodec/avcodec.h>

int
main(void)
{
	const char* muxers[] = { "mp3", "wav", "avi", "matroska", "mpeg", "ogg", "mp4", "mov", NULL };
	enum AVCodecID codecs[] = { AV_CODEC_ID_MP3, AV_CODEC_ID_FLAC, AV_CODEC_ID_AAC, AV_CODEC_ID_AC3,
		AV_CODEC_ID_VORBIS, AV_CODEC_ID_PCM_S16LE, AV_CODEC_ID_MPEG4, AV_CODEC_ID_NONE };
	printf("libavformat %d.%d\n", LIBAVFORMAT_VERSION_MAJOR, LIBAVFORMAT_VERSION_MINOR);
	for (int m = 0; muxers[m] != NULL; m++) {
		const AVOutputFormat* f = av_guess_format(muxers[m], NULL, NULL);
		printf("%-9s", muxers[m]);
		for (int c = 0; codecs[c] != AV_CODEC_ID_NONE; c++) {
			int r = f ? avformat_query_codec(f, codecs[c], FF_COMPLIANCE_NORMAL) : -999;
			printf(" %s=%d", avcodec_get_name(codecs[c]), r > 1 ? 1 : r);
		}
		printf("\n");
	}
	return 0;
}
