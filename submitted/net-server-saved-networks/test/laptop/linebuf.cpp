// Test only: writes the log line by line, so that it can be read while net_server runs.
#include <stdio.h>
static struct LineBuffer { LineBuffer() { setvbuf(stdout, NULL, _IOLBF, 0); } } sLineBuffer;
