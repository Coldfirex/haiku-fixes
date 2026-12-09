// mkprog IN OUT [restart]: decode IN and encode it again as a progressive JPEG (q90), with restart
// markers every <restart> MCU rows if given.
#include <stdio.h>
#include <stdlib.h>
#include <jpeglib.h>
int main(int argc, char** argv)
{
	if (argc < 3) return 2;
	FILE* in = fopen(argv[1], "rb"); FILE* out = fopen(argv[2], "wb");
	if (in == NULL || out == NULL) return 1;
	jpeg_decompress_struct d; jpeg_compress_struct c; jpeg_error_mgr e1, e2;
	d.err = jpeg_std_error(&e1); jpeg_create_decompress(&d); jpeg_stdio_src(&d, in);
	jpeg_read_header(&d, TRUE); jpeg_start_decompress(&d);
	c.err = jpeg_std_error(&e2); jpeg_create_compress(&c); jpeg_stdio_dest(&c, out);
	c.image_width = d.output_width; c.image_height = d.output_height;
	c.input_components = d.output_components; c.in_color_space = d.out_color_space;
	jpeg_set_defaults(&c); jpeg_set_quality(&c, 90, TRUE); jpeg_simple_progression(&c);
	if (argc > 3) c.restart_in_rows = atoi(argv[3]);
	jpeg_start_compress(&c, TRUE);
	JSAMPROW row = (JSAMPROW)malloc(d.output_width * d.output_components);
	while (d.output_scanline < d.output_height) {
		jpeg_read_scanlines(&d, &row, 1);
		jpeg_write_scanlines(&c, &row, 1);
	}
	jpeg_finish_compress(&c); jpeg_finish_decompress(&d);
	fclose(out); fclose(in);
	printf("%s: %ux%u progressive%s\n", argv[2], c.image_width, c.image_height, argc > 3 ? " with restarts" : "");
	return 0;
}
