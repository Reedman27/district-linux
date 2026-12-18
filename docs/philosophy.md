# Philosophy

These eight principles decide what goes into District Linux and what stays out. Each one says what it
means in practice, with an example from this repository. When two principles pull in different
directions, the trade-off is written down where the decision is made.

## 1. Open source first

Every part of the system is free software that anyone can read, change and share: AlmaLinux, GNOME,
USBGuard, Firefox, Ansible, the Flatpak apps. The project's own files are GPL-3.0-or-later.

*In practice:* a component with no open-source option is a reason to rethink the requirement, not to make
an exception quietly. The tray extension comes from EPEL rather than a closed tool; Bitwarden is the
password manager because its clients are open source.

## 2. Simplicity

Use what the distribution already ships, configured with its own tools, before adding anything new. Every
extra repository, script or service is something to update, secure and explain.

*In practice:* USB control is USBGuard from AlmaLinux AppStream, configured with plain-text rules, not a
custom udev script. Desktop settings are dconf keyfiles, not a login script. The one exception, the EPEL
tray extension, is limited to five packages and documented in [desktop.md](desktop.md).

## 3. Reuse hardware

Computers retired by businesses, or too old for the current Windows release, still run a modern desktop
well. Putting them in classrooms costs less and keeps them out of landfill.

*In practice:* the baseline is x86-64-v3 (roughly 2013 onwards), which is what AlmaLinux 10 requires. The
install keeps Wi-Fi firmware, microcode and printer drivers for a mix of models. Per-model differences
(webcams, Bluetooth) are handled by enrolling the model, not by requiring identical hardware.

## 4. Standardise the operating system, not every preference

Every student machine has the same OS, packages, security settings and app catalog. That's what makes a
fleet manageable. It doesn't mean every desktop must look identical.

*In practice:* screen lock, extension list and USB protection are locked. Wallpaper, dark mode, dock
position, favourites and app grid order are defaults the student can change. See
[desktop.md](desktop.md#what-students-can-still-change).

## 5. Restrict administration, not education

Students can't administer the machine: no sudo, no root password, SELinux `user_u`, no arbitrary software
installs, no flash drives. Those limits protect the machine and the next student who uses it. They are not
meant to limit learning.

*In practice:* restrictions are real boundaries (accounts, SELinux, USBGuard), not hidden menus. Approved
apps include creative and office tools. The terminal is not installed on student machines today; that's a
decision to revisit for classes that teach programming, ideally with a dedicated, still-confined setup
rather than by loosening the general one.

## 6. Centralise where it helps

One place holds the truth about how machines are configured: this repository. Ansible pushes it to every
machine. Central control is a tool for consistency, not a goal in itself.

*In practice:* the app list, Firefox policy, USB rules and desktop settings live in Ansible roles. Things
that work fine locally (the student's own files and preferences) stay local. Central logins (FreeIPA) and
classroom management are planned because they solve real problems, not because everything must be
central.

## 7. Document everything

Every setting has a comment saying what it does and why. Every decision has a reason written down. Every
test result says how it was obtained and what was *not* tested.

*In practice:* the Kickstart is commented line by line; [student-kickstart.md](student-kickstart.md),
[usb-policy.md](usb-policy.md) and [desktop.md](desktop.md) explain the design; test tables separate
syntax, automated, VM and physical testing, and say "not done" where it wasn't.

## 8. Understanding over dependency

The people running District Linux should be able to understand, fix and change it without the people who
wrote it, and without any particular vendor or tool.

*In practice:* plain files (Kickstart, keyfiles, rules, YAML) that can be read without special software;
standard tools (dnf, systemctl, usbguard, ansible); recovery steps written down for when things go wrong
([usb-policy.md](usb-policy.md#recovery)). Explanations are written for someone learning, not only for
experts.
