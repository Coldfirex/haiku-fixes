kernel/util: prototype-style definitions in inet_ntop.c

Kernel build stops at inet_ntop.c:57 with -Werror=old-style-definition.
Converts the three K&R definitions. No functional change.

Same family as RenkuOS/Source #716 (item 12076). Rebuild only.
