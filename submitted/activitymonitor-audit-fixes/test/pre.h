#include <new>
#include <map>
#include <set>
#include <vector>
#include <algorithm>
#include <string>
#include <math.h>
#include <cmath>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#if __GNUC__ < 3
// gcc 2's <cmath> hides the integer abs() for bigtime_t
inline long long abs(long long x) { return x < 0 ? -x : x; }
#endif
