// Stack::Push() when realloc() fails: the array must not be written beyond its size
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <SupportDefs.h>
static bool sFail;
static size_t sSize;
static char* sArray;
static void* test_realloc(void* p, size_t size)
{
	if (sFail)
		return NULL;
	// 256 guard bytes behind the array
	char* a = (char*)(realloc)(p, size + 256);
	memset(a + size, 0xa5, 256);
	sSize = size;
	return sArray = a;
}
#define realloc(p, s) test_realloc(p, s)
#include "Stack.h"
#undef realloc
int main()
{
	Stack<int32> stack;
	for (int32 i = 0; i < 16; i++)
		stack.Push(i);
	sFail = true;
	status_t first = stack.Push(100), second = stack.Push(101);
	int damaged = 0;
	for (int i = 0; i < 256; i++)
		damaged += (unsigned char)sArray[sSize + i] != 0xa5;
	sFail = false;
	status_t third = stack.Push(16);
	int wrong = 0;
	int32 v;
	for (int32 i = 16; i >= 0; i--)
		wrong += !stack.Pop(&v) || v != i;
	printf("without memory: %s, %s; bytes written beyond the array: %d; afterwards: %s, %d wrong values\n",
		strerror(first), strerror(second), damaged, strerror(third), wrong);
	return damaged != 0 || wrong != 0;
}
