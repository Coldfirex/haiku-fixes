Some text that users see still named Haiku. This changes it to RenkuOS in DriveSetup, the BFS format panel, the FAT and Intel disk add-ons, and Installer.

## What changed

1. DriveSetup's four alerts about setting a disk up for booting (raw disk, empty disk, the partition failure message, and the EFI note) now say RenkuOS.
2. The BFS initialize panel's note ("Any volume that is intended for booting ... must have query support enabled") now says RenkuOS.
3. The `long_info` of the FAT and Intel disk add-ons now says "RenkuOS ... disk add-on."
4. Installer's "no BFS partition" status said RenkuOS only under `HAIKU_DISTRO_COMPATIBILITY_OFFICIAL`. RenkuOS builds use `--distro-compatibility default`, so they showed "This operating system has to be installed ...". It now always names RenkuOS. That key is already in the Installer catalogs.
5. The 31 BFS add-on catalogs change in the same commit: the key, the translations, and the header fingerprint, recomputed for the new key. A catalog whose fingerprint does not match its keys is refused by the plain-text catalog loader. The DriveSetup strings are newer than its catalogs, so those are not touched.

Not changed: application signatures (`application/x-vnd.Haiku-*`), because settings, catalogs and launching depend on them; copyright lines; file names such as `haiku_loader.efi`; code comments.

36 files, +75/−83. No other open PR touches these files.

## Revert plan

Revert the single commit. Only strings and catalogs change, so nothing else depends on it; a revert brings back the Haiku wording and the old BFS catalog keys and fingerprints together.

## How this was tested

- x86_64 (VirtualBox VM, RenkuOS 3596 base, build tree with this commit applied): DriveSetup, Installer, and the bfs, fat and intel disk add-ons build with no errors.
- x86_gcc2h (Proxmox VM 109, 32-bit): the changed objects (DriveSetup MainWindow.o, Installer InstallerWindow.o, the bfs, fat and intel disk add-ons) build with no errors. The rebase onto current main left every changed file byte-identical, so this build is for the same files.
- BFS catalog at runtime (x86_64, 3596): built the catalogs from this branch, put the German `de.catalog` for `x-vnd.Haiku-BFSAddOn` in `~/config/non-packaged`, and looked the note up with `BCatalog` in a small test program. The stock catalog gives fingerprint 1570987954, translates the old Haiku key, and does not know the new one. The new catalog loads (InitCheck: No error) with fingerprint 585786899, translates the new RenkuOS key, and no longer has the old one.
- A check that recomputes the fingerprint of every catalog on main from its keys matches all 32 BFS catalogs on main, and the 31 changed ones with this commit.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
