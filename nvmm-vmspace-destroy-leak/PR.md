Title: nvmm: free the guest address space when a machine is destroyed
Branch: nvmm-vmspace-destroy-leak

Every destroyed NVMM machine left its guest address space behind: about 17 KB of memory and 5 KB of kernel heap. The memory stays lost after the application exits.

`os_vmspace_destroy()` drops its reference with `Put()`. `Put()` deletes an address space only when it finds it in the table of team address spaces. The guest address space is a `VMVirtualAddressSpace` with ID -1 and was never added to that table, so the object was never deleted, along with its EPT/RVI translation map and the map's page tables.

The fix calls `RemoveAndPut()`, so the address space's areas are deleted first, and then deletes the address space itself. Nothing else references it at that point: the machine is being destroyed under its write lock, and no vCPU can run.

Haiku has `RemoveAndPut()` here since da51075c78 (ticket #20428). That deletes the areas, but `RemoveAndPut()` ends in the same `Put()`, so Haiku master still leaks the address space object and translation map.

## Found by / Standard / Other systems

- Found by an NVMM stress test written for this audit (`nvstress life`, in the hf record): 4 threads create a machine, map guest RAM, run a vCPU, add a second vCPU and destroy the machine, in a loop for 30 s. System memory and kernel areas are compared before the test and after the process has exited.
- NetBSD and DragonFly free the guest vmspace with `uvmspace_free()` / `vmspace_free()`, which tears down the pmap. This was a gap in the Haiku glue.

## Revert plan

Revert the commit. Nothing depends on it.

## How this was tested

On a Dell XPS 15 9560 (Intel i7-7700HQ, VMX with EPT), running a kernel and nvmm driver built from main 5aaed4d862. Main's driver and this branch's driver were each installed in turn as the only nvmm driver, with a reboot in between.

| Test | main | this change |
|---|---|---|
| `nvstress life` (1904 machines), used pages after the process exited | +8175 (about 4.3 pages per machine; twice the machines, twice the loss) | −28 |
| same, kernel area RAM | +9768 KB | +300 KB (heap slack, not growing) |
| `nvstress killmap` (50 teams killed while mapping and running) | | +13 pages, nothing left behind |
| in-tree io_assist / mem_assist | all 52 pass | all 52 pass |

Soak, 30 minutes with the os_vmobj_map() lock-order fix (a separate PR) also applied, 15 minutes of `maplock2` and then 24 rounds of `life` + `killmap`: used memory rose once (+11721 pages, as caches filled) and then stayed flat over 3 further `life` and 3 further `killmap` rounds (−295 pages).

Real guests: Alpine Linux 3.25 under QEMU 8.2.2 `-accel nvmm` (4 vCPUs, 1 GB), with all the NVMM fixes from this audit: 3 boot + workload + poweroff runs, 3 runs killed mid-workload and 3 VMs at once; used pages changed by a few hundred per batch, no growth per VM.


32-bit: not applicable. NVMM is built and packaged for x86_64 only (`nvmm@x86_64`).

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
