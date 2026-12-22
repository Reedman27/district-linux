# District Linux

> **On GitHub? This is a read-only mirror.** The project lives on Forgejo:
> [serverhat.tail973a97.ts.net:8443/Reedman27/district-linux](https://serverhat.tail973a97.ts.net:8443/Reedman27/district-linux).
> Open issues and pull requests there.

[![License: GPL v3](https://img.shields.io/badge/license-GPLv3-blue.svg)](LICENSE)
[![Platform: AlmaLinux 10](https://img.shields.io/badge/platform-AlmaLinux%2010-0f4266.svg)](https://almalinux.org)
[![Status: pre-pilot](https://img.shields.io/badge/status-pre--pilot-orange.svg)](#project-status)

**District Linux turns donated and refurbished computers into managed school
workstations running AlmaLinux 10 and GNOME.** One Kickstart file installs a
student machine with no questions asked; Ansible keeps it configured afterwards.
Students get a normal, complete desktop with approved apps. What they can't do
is administer the machine, install arbitrary software, or plug in a flash drive.

Everything here is open source, readable, and meant to be understood by the IT
staff who run it, not just copied.

| | |
|---|---|
| **Install it** | [Installing a student workstation](#installing-a-student-workstation) · [Kickstart explained](docs/student-kickstart.md) |
| **Manage it** | [Ansible playbook](ansible/) · [USB policy and recovery](docs/usb-policy.md) · [Student desktop](docs/desktop.md) |
| **Understand it** | [Philosophy](docs/philosophy.md) · [Audit 2026-12-17](docs/audit-2026-12-17.md) |
| **Help build it** | [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md) |

> **`kickstart/student.ks` erases every disk in the computer it installs.** Test in a VM or on a
> machine with nothing on it.

---

## What it's for

- **Classroom and lab computers.** A school standardises dozens of mixed-model PCs on one image that
  installs unattended from a USB stick or the network.
- **Keeping old hardware useful.** Computers too old for the current Windows release, or retired by
  another organisation, become reliable student machines instead of e-waste.
- **Students who share machines.** Every student gets the same desktop, the same approved apps and the
  same protections; their own files and preferences stay theirs.
- **A small IT team.** One person can rebuild a machine by reinstalling it, change a setting on every
  machine with one Ansible run, and read exactly what each setting does.
- **Learning Linux administration.** Every file is commented in plain language. The docs explain why each
  choice was made, what was tested, and what wasn't.

Not (yet) covered: teacher and IT workstations, central logins (FreeIPA), classroom management (Veyon),
and a web filter. See [Project status](#project-status).

## Goals

1. A student workstation that installs with **zero questions** and is usable on first boot.
2. Students **can't change the system**, but can use and personalise the desktop.
3. Security comes from **real boundaries** (no admin rights, SELinux, USB device control), not from hiding
   menus.
4. **Every setting is in one place** in the repository, readable, and applied the same way to every machine.
5. **Honest documentation:** what was tested, how, and what is still unknown.

## Platform

| | |
|---|---|
| OS | AlmaLinux 10 (checked against 10.3), x86-64-v3 CPUs (roughly Intel Haswell / AMD Excavator, 2013+) |
| Desktop | GNOME 49 (Wayland) |
| Browser | Firefox ESR (system package), managed by policy |
| Apps | Flatpak, from a filtered Flathub catalog |
| Install | Anaconda Kickstart (`kickstart/student.ks`), DVD ISO |
| Ongoing management | Ansible (`ansible/student.yml`), over SSH |
| USB control | USBGuard 1.1 |
| Mandatory access control | SELinux enforcing; students are confined `user_u` |

## Philosophy

Short version (the reasoning is in [docs/philosophy.md](docs/philosophy.md)):

- **Open source first.** Every component is free software that anyone can inspect.
- **Simplicity.** Use what the distribution already ships before adding anything.
- **Reuse hardware.** Old computers are a resource, not waste.
- **Standardise the OS, not every preference.** Lock what protects the machine; leave wallpaper, dock
  position and app layout to the student.
- **Restrict administration, not education.** Students can't administer the machine, but nothing stops
  them learning.
- **Centralise where it helps.** One source of truth for settings; not central control for its own sake.
- **Document everything.** A setting nobody can explain is a setting nobody can maintain.
- **Understanding over dependency.** IT staff should be able to run this without the people who wrote it.

## Features

**Unattended install**
- One Kickstart: disk layout, accounts, packages, services and all configuration. No prompts.
- Full GNOME Workstation package set, including Wi-Fi firmware, printing and accessibility.
- GRUB password, so boot entries can't be edited to get a root shell.

**Accounts and administration**
- Root locked. One IT account (`itadmin`, in `wheel`) with SSH **key-only** login.
- SSH limited to the `district-it` group. Students can't log in over SSH.
- Students are not in `wheel` (no sudo) and are mapped to the SELinux `user_u` role (no `su`, `sudo` or
  setuid programs, even if they found a password).

**USB devices** ([docs/usb-policy.md](docs/usb-policy.md))
- USBGuard, **default deny**: only keyboards, mice and hubs are allowed. Flash drives, phones, tablets,
  external disks, USB network adapters, webcams and everything else are blocked at the device level,
  before any driver loads.
- Composite devices are handled: a "keyboard" that also contains a storage or network interface is
  blocked as a whole.
- Built-in hardware (webcam, Bluetooth) is enrolled per computer model, from reviewed rules files.
- GNOME's own USB protection is turned off, because it would allow every device while the screen is
  unlocked.

**Student desktop** ([docs/desktop.md](docs/desktop.md))
- A dock (Dash to Dock), a system tray for apps like Bitwarden (AppIndicator), an Applications menu and a
  Places menu.
- Minimise and maximise buttons; the app grid sorted A–Z; start on the desktop, not the overview.
- Screen locks after 10 minutes. No run-command box, no user administration, no terminal.
- Students **can't install GNOME extensions**; the enabled set is fixed. Wallpaper, dock settings,
  favourites and app layout stay changeable.

**Apps and browser**
- Approved apps from a **filtered Flathub**: the system only sees apps listed in
  `/etc/district/student-apps.txt` (LibreOffice, GIMP, VLC, Audacity, Bitwarden, the Bazaar store).
- A daily timer installs newly approved apps and applies Flatpak updates.
- Firefox policy: uBlock Origin force-installed (also in private windows), other extensions blocked except
  an allow-list, no `about:config`, no developer tools.
- Automatic **security** updates for the OS (`dnf-automatic`).

**Management and testing**
- Ansible roles (`usbguard`, `student_desktop`, `student_apps`) own the configuration after install. The
  Kickstart writes byte-identical copies of the same files; a test fails if they drift apart.
- `tests/validate.sh`: Kickstart syntax, shell syntax, JSON, systemd units, Ansible syntax, drift check.

## Installing a student workstation

Requirements: an x86-64-v3 computer (it erases its disks), the AlmaLinux 10 x86_64 **DVD** ISO, and
network access during install (for the tray extension; if that fails, Ansible installs it later).

1. **Copy and fill in the placeholders.** In a *local* copy of `kickstart/student.ks`, replace the four
   `REPLACE_ME` values. Never commit the filled-in file.

   ```bash
   openssl passwd -6           # itadmin's sudo password, then the test student's
   grub2-mkpasswd-pbkdf2       # GRUB password hash
   cat ~/.ssh/id_ed25519.pub   # the IT machine's public SSH key
   ```

2. **Validate it.**

   ```bash
   python3 -m venv ~/.venvs/ks && ~/.venvs/ks/bin/pip install pykickstart
   ~/.venvs/ks/bin/ksvalidator -v RHEL10 student.ks
   ```

3. **Install.** Either bake it into the ISO (`sudo dnf install lorax`):

   ```bash
   mkksiso --ks student.ks AlmaLinux-10-x86_64-dvd.iso District-Student.iso
   ```

   or serve it (`python3 -m http.server 8000`) and add `inst.ks=http://YOUR-IP:8000/student.ks` to the
   installer's boot line.

4. **Check it.** About 5 minutes after first boot the approved apps install. From the IT machine:
   `ssh itadmin@HOST 'systemctl list-timers; flatpak list --system --app; sudo usbguard list-devices'`.
   The install log is `/root/ks-post.log`. The full checklist is in
   [docs/student-kickstart.md](docs/student-kickstart.md#validating-and-testing-safely).

Before installing on real student machines, **enrol each computer model's built-in hardware** (webcam,
Bluetooth): see [docs/usb-policy.md](docs/usb-policy.md#enrolling-hardware).

## Administering

Day-to-day changes go through Ansible, from an IT machine with the `itadmin` key:

```bash
cd ansible
cp inventory.example.ini inventory.ini      # list your student machines (not committed)
ansible-playbook student.yml --ask-become-pass
```

| To change… | Edit | Then |
|---|---|---|
| Approved apps | `ansible/roles/student_apps/files/student-apps.txt` | run the playbook; machines install it within a day |
| Firefox policy | `ansible/roles/student_apps/files/policies.json` | run the playbook |
| Locked desktop settings / extensions | `ansible/roles/student_desktop/files/dconf/` | run the playbook |
| Allowed USB hardware | add `ansible/roles/usbguard/files/models/50-model-*.conf` | run the playbook |

If you change a file the Kickstart also writes, copy the change into `kickstart/student.ks` too;
`tests/validate.sh` tells you if you forgot.

## Testing

```bash
tests/validate.sh
```

Every claim in the docs says at which of four levels it was checked:

| Level | What it means | Status |
|---|---|---|
| **Syntax** | the file parses (ksvalidator, `bash -n`, JSON, `systemd-analyze verify`, `ansible-playbook --syntax-check`) | all pass |
| **Automated / container** | the `%post` script and the Ansible playbook run in a real AlmaLinux 10.3 container with the real packages; settings checked as the student user; Firefox run headless with the policy | all pass; playbook idempotent |
| **VM** | a full install in a virtual machine | **not done yet** |
| **Physical** | real hardware, real USB devices plugged in | **not done yet** |

USB enforcement in particular has only been checked by **simulating the rules** against real device
descriptors. USBGuard has not yet blocked a real device on a District Linux install.

## Known limitations

- **Never installed in a VM or on hardware.** Anaconda ordering, GRUB, a real SELinux session, polkit
  prompts and USB enforcement on real devices are untested.
- **A USB device that only claims to be a keyboard is allowed** (for example a keystroke-injection
  gadget). USBGuard checks what a device says it is, not what it does.
- Students can install Flatpaks into their own account (AlmaLinux 10 has no parental controls).
- App updates aren't reviewed by IT before they arrive.
- No disk encryption, no web filter, no central logins yet.
- The tray extension comes from EPEL (a community repository), restricted to five packages.

More in [docs/student-kickstart.md](docs/student-kickstart.md#known-limitations).

---

## Development & AI Assistance

District Linux was developed with substantial assistance from Anthropic's Claude AI models, primarily
Claude Opus (including Opus 5.6).

The models assisted with research, the Kickstart and Ansible configuration, testing, security review and
documentation.

The project is maintained by Reedman27, who directs development, makes project decisions and reviews
changes.

AI-assisted development is an important part of the project's workflow, with changes subject to testing
and review. Test results in this repository are reported as they happened, including what was not tested.

*District Linux is an independent project. It is not affiliated with, sponsored by, or endorsed by
Anthropic, the AlmaLinux OS Foundation, Red Hat, the GNOME Foundation or Mozilla.*

---

## Contributing

Bug reports, corrections and pull requests are welcome, especially from people who run school IT. Start
with [CONTRIBUTING.md](CONTRIBUTING.md).

## Bugs and support

- **Found a bug or have an idea?** Open an issue on the
  [repository](https://serverhat.tail973a97.ts.net:8443/Reedman27/district-linux/issues).
- **Security problem?** Don't post details publicly. See [SECURITY.md](SECURITY.md).
- District Linux is maintained in spare time. Help is best-effort and there's no support SLA.

## Project status

**Pre-pilot.** The student workstation is designed, audited, syntax-checked and container-tested. It has
not been installed in a VM or on real hardware, and no school uses it yet. Teacher and IT roles, FreeIPA
logins, Veyon, a district Flatpak repository and a web filter are planned, not built.

## License and credits

District Linux is free software, released under the
[GNU General Public License v3.0 or later](LICENSE) (GPL-3.0-or-later). © 2026 Reedman27.

In plain terms: you can use it, study it, change it and share it. If you distribute a modified version,
you must share your changes under the same license.

This repository contains configuration only. It doesn't bundle anyone else's software: AlmaLinux, GNOME,
the GNOME extensions, USBGuard, Firefox, uBlock Origin and the Flatpak apps are downloaded from their own
repositories during install, under their own licenses. See
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
