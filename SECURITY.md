# Security

## Reporting a vulnerability

If you find a way for a student account to get around a District Linux protection (gain root or IT access,
use a blocked USB device, install unapproved software, disable the screen lock, read another user's files),
please **don't open a public issue**. Contact the maintainer, Reedman27, privately through the repository
host, with:

- what you did, step by step,
- the AlmaLinux version and District Linux commit,
- what you expected to stop you.

You'll get a reply when the maintainer is available; this is a spare-time project with no SLA. Problems in
AlmaLinux, GNOME, USBGuard, Firefox or another upstream project should also go to that project.

## What the student workstation is meant to protect

| Boundary | Enforced by |
|---|---|
| Students can't become root or IT | no `wheel`, root locked, SELinux `user_u` (no `su`/`sudo`/setuid), GRUB password |
| No remote logins as students | sshd `AllowGroups district-it`, keys only |
| Unapproved USB devices don't work | USBGuard default-deny ([docs/usb-policy.md](docs/usb-policy.md)) |
| System-wide software is IT's choice | no GNOME Software, filtered Flathub, polkit `auth_admin` for system installs |
| Screen locks; extensions fixed | locked dconf keys ([docs/desktop.md](docs/desktop.md)) |
| Browser extensions are vetted | Firefox enterprise policy |

## Known gaps (not vulnerabilities)

These are documented and accepted for now:

- A USB device presenting only keyboard/mouse interfaces is allowed (keystroke injection).
- Students can install Flatpaks into their own home directory.
- No disk encryption; someone with the machine and a screwdriver can read the disk.
- Firmware (BIOS/UEFI) passwords and boot order must be set by hand on each machine.
- Nothing has been tested in a VM or on hardware yet; see the README's testing table.

## Secrets in this repository

The repository contains **no** real passwords, hashes or keys. The Kickstart has four `REPLACE_ME`
placeholders that are filled in a local copy, which must never be committed. `ansible/inventory.ini` is
git-ignored.
