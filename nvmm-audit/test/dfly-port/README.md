# NVMM demo programs ported to RenkuOS

calc-vm, toyvirt and smallkern, the libnvmm demonstrators by Maxime Villard
(BSD licence, headers kept), as shipped in DragonFly BSD
(`test/nvmm/calc-vm.c`, `test/nvmm/demo/`). The upstream sources are not
changed: RenkuOS builds come from `build.sh` and the stand-in headers.

| Program | What it exercises |
|---|---|
| calc-vm | smallest guest: real mode, `add; hlt`, read back a register |
| toyvirt | a toy VMM: loads a 64-bit ELF, I/O and memory assists, CPUID masks (`NVMM_VCPU_CONF_CPUID` hides NX), event injection (#GP, NMI, interrupts) |
| smallkern | the guest for toyvirt: long mode, TSS/IDT, APIC base, CPUID, LAPIC, then faults that toyvirt answers by injecting events |

## Build and run (on the RenkuOS machine)

    sh build.sh                       # out/calc-vm, out/toyvirt, out/smallkern
    out/calc-vm 3 4                   # Result: 7
    out/toyvirt out/smallkern         # compare with demo/README.txt

`build.sh` expects the RenkuOS source in `~/nvmm/src` (for `nvmm.h`), as the
other tests in this folder do; edit `NV` to point elsewhere.

## Porting notes

- `compat/`: the BSD kernel headers smallkern includes (segment descriptors,
  TSS, control-register and MSR bits), with the DragonFly names, plus a
  freestanding `stdint.h`: RenkuOS's gcc ships none.
- `compat-user/`: `sys/elf64.h` mapped to RenkuOS's `<kernel/elf.h>`, and the
  four CR0 bits toyvirt takes from `<machine/specialreg.h>`.
- smallkern is built with `-mno-sse`: gcc 15 clears small structures with SSE
  stores, and smallkern runs with CR0.TS set and no IDT until `main()` has
  set them up, so the first SSE store triple-faults the guest. Its FPU test
  (a float in `trap()`) then uses the x87, so `build.sh` compiles a copy of
  `main.c` with an `fninit` after its `clts()`: the x87 reset state has every
  exception unmasked, and the first `fadd` would raise #MF, re-enter `trap()`
  and raise it again until the stack runs into the page tables.

## Results on RenkuOS (2026-12-11, i7-7700HQ, VMX)

- calc-vm: 200 of 200 correct.
- toyvirt/smallkern: identical to `demo/README.txt` once NVMM copies its
  ioctl structures the right way (nvmm-user-copy-order). Before that fix the
  guest reported "[!] PG_NX is enabled!": toyvirt's CPUID mask never reached
  the kernel.

## Related tests here

- `../cpuidmask.c`: checks that `NVMM_VCPU_CONF_CPUID` masks and exits work, that
  the configuration ioctl leaves the caller's structure alone, and that
  `NVMM_CTL_MACH_INFO` answers. Build:
  `gcc -O2 -I/boot/system/develop/headers/bsd -I$S/headers/libs/nvmm
  -I$S/src/libs/nvmm -I$S/src/add-ons/kernel/drivers/nvmm -o cpuidmask
  cpuidmask.c -lnvmm -lbsd` (S = RenkuOS source).
- `../kut.sh`: runs kvm-unit-tests (x86_64 `.flat` files built elsewhere)
  under `qemu-system-x86_64 -accel nvmm` or `tcg`.
