# DRAFT pull request description (edit before use; the contributor writes the final text)

Title: WebPositive: keep pasted URL input from being replaced

Target: RenkuOS/Source `main`. One commit.
Branch: Coldfirex/Source `webpositive-url-paste-lock`.

When you type in the address bar, WebPositive stops page loads from
replacing your text. Pasting, cutting, clearing from the context menu
and dropping text didn't get that protection, so a page that was still
loading could replace a URL you had just pasted. These edits now protect
the text the same way typing does.

## How this was tested

Proxmox/QEMU VM, x86_64, WebPositive built from this branch. Builds
with -Werror; also type-checked as 32-bit x86.

- Typing in the address bar works as before.
- A URL pasted into the address bar while a page loads stays there.
