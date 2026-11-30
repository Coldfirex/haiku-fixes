# virtio_net: use user_memcpy for multicast add/remove

Status: **merged** in RenkuOS/Source
[PR 717](https://github.com/RenkuOS/Source/pull/717) / merge `affd57c7`
(commit `c01398cb`). Do not re-push. Do not apply on current RenkuOS main.

- Merged: 2026-11-29 by KevinAdams05
- Not on Haiku Gerrit.

ETHER_ADDMULTI and ETHER_REMMULTI copied or compared the user buffer
with plain memcpy/memcmp. Other ioctl cases in the same function already
used user_memcpy. This could fault under SMAP.

Copy the address into a kernel buffer first.

Drop the virtio_net overlay for this change once you run a RenkuOS
build that includes `affd57c7`:
`~/config/non-packaged/add-ons/kernel/drivers/network/virtio_net`
