Title: nvmm: lock the address space before the cache in os_vmobj_map()
Branch: nvmm-vmobj-map-lock-order

`os_vmobj_map()` locked the vmobj's cache first and then write-locked the address space. A page fault takes the same two locks the other way round: `vm_soft_fault()` read-locks the address space and then locks the area's cache.

So when a guest touches its RAM (the fault goes through `os_vmspace_fault()` to `vm_soft_fault()`) while another thread maps the same host memory into the guest again, the two threads can each hold the lock the other wants. A host thread touching that memory gets stuck the same way. After that:

- the threads can't be killed, so the team never goes away;
- every later NVMM user hangs too, because `nvmm_machine_create()` write-locks each machine slot, including the stuck one;
- only a reboot clears it.

Any application that can open `/dev/misc/nvmm` can trigger it.

The fix takes the address space lock first, as the rest of the VM does. It also releases that lock if locking the cache fails. The old code returned with the cache still locked when `WriteLock()` failed.

Haiku master has the same code.

## Found by / Standard / Other systems

- Found by an NVMM stress test written for this audit (`nvstress maplock2`, in the hf record): a vCPU keeps writing to guest RAM, one thread remaps that RAM every 0.5 ms, and another maps the same host range at a second guest address in a tight loop.
- Haiku's VM documents the lock order in `vm_map_cache()` ("hold the lock of the cache and the write lock of the address space"), and its own callers take the address space first.
- NetBSD and DragonFly use `uvm_map()` / `vm_map_find()` here, which take only the map lock and lock the object inside it, so this order problem is specific to the Haiku glue.

## Revert plan

Revert the commit. Nothing depends on it.

## How this was tested

On a Dell XPS 15 9560 (Intel i7-7700HQ, VMX with EPT), running a kernel and nvmm driver built from main 5aaed4d862. Main's driver and this branch's driver were each installed in turn as the only nvmm driver, with a reboot in between.

| Test | main | this change |
|---|---|---|
| `nvstress maplock2` (guest faults + remap + alias map) | all 5 threads stuck within 1 s; still there 5 s after SIGKILL; NVMM unusable until reboot | 120 s, ~8 M alias maps, no hang |
| `nvstress maplock` (remap while the guest writes) | passes | passes |
| in-tree io_assist / mem_assist | all 52 pass | all 52 pass |
| in-tree preempt_race, 60 s | ok | ok |

Soaks, 30 minutes each: with the guest address space leak fix (a separate PR) also applied, 15 minutes of `maplock2` (1.47 M guest runs, 1.70 M remaps) and then 24 rounds of `life` + `killmap`, no hang; the same with all four NVMM fixes from this audit, 1.31 M runs, 1.70 M remaps, 24 rounds, no hang.

Real guests on top: Alpine Linux 3.25 under QEMU 8.2.2 `-accel nvmm`, 4 vCPUs, 1 GB: 5 runs of boot + workload (filling and hashing ~600 MB of guest RAM) + poweroff, 5 runs killed with SIGKILL mid-workload, 3 VMs at once; all ok. Main passes these real-guest runs too: QEMU doesn't hit the race in normal use, it takes concurrent remapping and aliasing of guest memory while vCPUs fault.


32-bit: not applicable. NVMM is built and packaged for x86_64 only (`nvmm@x86_64`).

Assisted-by: Claude Opus 5.5

🤖 Generated with [Claude Code](https://claude.com/claude-code)
