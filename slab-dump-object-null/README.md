kernel/slab: do not pass NULL to kprintf in dump_object_info

Kernel build stops at Slab.cpp:366 with -Werror=format-overflow
('%s' directive argument is null). Print "unknown" instead of NULL.

Same family as RenkuOS/Source #716. Rebuild only.
