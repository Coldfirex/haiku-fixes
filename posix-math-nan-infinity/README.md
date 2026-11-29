posix/math.h: do not redefine NAN and INFINITY

Kernel build stops at strtod.c with 'NAN' redefined [-Werror]; gcc's
float.h already defines both. Guard the gcc4+ definitions with #ifndef.

Same family as RenkuOS/Source #716 (item 12074). Header change, so it
rebuilds a lot.
