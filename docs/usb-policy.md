# USB device policy (USBGuard)

Student workstations use **USBGuard** to decide, for every USB device, whether the computer may use it at
all. The policy is **default deny**: keyboards, mice and hubs are allowed; everything else is blocked.

This page explains how it works, what it blocks, how to allow a computer's built-in hardware, how to get a
machine back if the policy blocks something it shouldn't, and what has (and hasn't) been tested.

## Why USBGuard, and not just "hide the flash drive"

Hiding removable drives in the file manager, or blacklisting the `usb-storage` driver, only covers one
kind of device. A blocked driver can be bypassed by another driver (UAS, MTP over `ff` vendor interfaces),
and does nothing about USB network adapters, phones or anything else.

USBGuard works one level lower. The Linux kernel lets a program decide whether each newly connected USB
device is **authorised**. Until it is, no driver binds to it: a blocked flash drive never becomes a disk, a
blocked network adapter never becomes a network interface. USBGuard is that program. It is packaged in
AlmaLinux 10 AppStream (`usbguard` 1.1.4), has an SELinux policy (`usbguard-selinux`), and reads plain-text
rules files, so the policy can be reviewed and deployed with Ansible.

Considered and not used:

| Option | Why not |
|---|---|
| `usb-storage` / `uas` blacklist (modprobe) | storage only; phones (MTP), network adapters and the rest still work |
| udev rules setting `authorized=0` | possible, but hand-written; USBGuard is the maintained tool for exactly this |
| GNOME "USB protection" (gsd-usb-protection) | it *uses* USBGuard, and allows every device while the screen is unlocked (see below) |
| Hiding drives in GNOME | cosmetic; the device still works |

## The rules

Rules live in `/etc/usbguard/rules.d/` (the folder `usbguard-daemon.conf` points `RuleFolder=` at). Files
are read in name order and **the first matching rule decides**. A device no rule matches is blocked
(`ImplicitPolicyTarget=block`).

`10-district-base.conf` (source: `ansible/roles/usbguard/files/10-district-base.conf`):

```
allow with-interface match-all { 09:*:* }    # hubs
allow with-interface match-all { 03:*:* }    # keyboards, mice: EVERY interface must be HID
```

USB devices describe themselves as one or more *interfaces*, each with a class: `03` HID (keyboard, mouse,
game controller), `08` mass storage, `06` still image / MTP (phones, cameras), `0e` video (webcams), `01`
audio, `e0` wireless (Bluetooth), `ff` vendor-specific (many network adapters, phones, dongles), `09` hub.

`match-all` is what handles **composite devices**: the rule only matches if *every* interface is in the
list. A wireless keyboard receiver with three HID interfaces passes. A "keyboard" that also exposes a mass
storage interface does not match either rule, so the whole device is blocked. (The alternative,
`with-interface one-of`, would let that device through.)

Daemon settings (`usbguard-daemon.conf`, set by the Kickstart and by Ansible):

| Setting | Value | Meaning |
|---|---|---|
| `ImplicitPolicyTarget` | `block` | no rule matched → blocked |
| `PresentDevicePolicy` | `apply-policy` | devices already plugged in when USBGuard starts are checked too |
| `PresentControllerPolicy` | `keep` | the computer's own USB controllers (root hubs) are left alone |
| `InsertedDevicePolicy` | `apply-policy` | newly plugged devices are checked |
| `IPCAllowedUsers` / `IPCAllowedGroups` | `root` / `wheel` | only admins can use the `usbguard` command |

## What is allowed and blocked

| Device | Interfaces | Result |
|---|---|---|
| USB keyboard, mouse, wireless receiver | all `03` | **allowed** |
| Hub, dock hub, monitor hub | `09` | **allowed** (each device behind it is checked separately) |
| Flash drive, external disk, card reader | `08` | blocked |
| Phone or tablet (MTP, PTP, tethering) | `06`, `ff`, `02`/`0a` | blocked |
| USB network adapter (e.g. ASIX AX88179) | `ff` | blocked |
| Wi-Fi or Bluetooth dongle | `ff` / `e0` | blocked |
| USB headset | `01` + `03` | blocked (not all-HID) |
| Webcam, including built-in ones | `0e` | blocked unless enrolled |
| Printer | `07` | blocked unless enrolled |
| Keyboard with a hidden storage or network interface | `03` + `08`/`ff` | blocked |
| **A gadget that only presents a keyboard** (keystroke injector) | `03` | **allowed**: see limitations |

How this was checked: the rules were evaluated against the device descriptors of real hardware
(`usbguard generate-policy` output from a development machine, plus the descriptor classes above) with a
rule-logic simulation. That is an **automated** check of the rules, not physical enforcement. See
[Testing](#testing).

## GNOME's USB protection is turned off

GNOME's settings daemon has its own "USB protection" feature. When the `usbguard-dbus` bridge is
installed, it adds the rule `allow id *:* label "GNOME_SETTINGS_DAEMON_RULE"` while the screen is
unlocked, which would allow **every** device. District Linux:

1. does not install `usbguard-dbus` (or `usbguard-notifier`): `-usbguard-dbus` in the Kickstart's
   `%packages`, `state: absent` in Ansible;
2. sets and **locks** `org.gnome.desktop.privacy usb-protection=false` in dconf.

A side effect: students get no desktop notification when a device is blocked. It just doesn't work.

## Enrolling hardware

Built-in webcams, Bluetooth and card readers are USB devices too, and the base rules block them. Allow
them per **computer model**, not per machine and not by class.

1. Take one reference machine of the model, with nothing unusual plugged in, installed from the Kickstart.
2. List what is connected and what USBGuard decided:

   ```bash
   sudo usbguard list-devices
   ```

3. Generate rules for what is there now, as a starting point:

   ```bash
   sudo usbguard generate-policy --no-hashes > /tmp/model.conf
   ```

4. **Review it.** Keep only the internal devices you want (webcam, Bluetooth, fingerprint reader…). Delete
   lines for hubs and keyboards (already allowed) and for anything plugged in. Remove `serial` and `hash`
   fields so the rule covers every machine of the model, and add `with-connect-type "hardwired"` where
   USBGuard reports it, so the rule only matches the device soldered inside, not the same model plugged in
   from outside:

   ```
   # Example (made-up IDs): a laptop model's built-in webcam
   allow id 0bda:5520 name "Integrated_Webcam_HD" with-interface equals { 0e:01:00 0e:02:00 } with-connect-type "hardwired"
   ```

5. Save it as `ansible/roles/usbguard/files/models/50-model-<model>.conf`, commit it, and run the playbook.
   Every `*.conf` in that folder is copied to `/etc/usbguard/rules.d/`.
6. On the reference machine, `sudo usbguard list-devices` should now show the device as `allow`.

Prefer leaving a device blocked to allowing a whole class. If a model needs a USB network adapter for
wired networking, enrol that exact adapter (`id` and `with-interface equals`), never `ff:*:*`.

## Recovery

If the policy blocks something a machine needs (for example a keyboard with an unusual extra interface):

**Over SSH (normal case).** SSH doesn't depend on USB.

```bash
ssh itadmin@HOST
sudo usbguard list-devices --blocked
sudo usbguard allow-device <number>        # this boot only
sudo usbguard allow-device -p <number>     # also writes a permanent rule
```

A permanent rule made with `-p` lives only on that machine. Turn it into a reviewed model file (above) so
Ansible doesn't drift from reality, and so the next reinstall has it.

**No network, no working keyboard.** Use a plain USB keyboard (all-HID; nearly every basic keyboard is).
If even that fails, at the GRUB menu press `e` (needs the GRUB password), add
`systemd.mask=usbguard.service` to the `linux` line and press Ctrl+X. That boot runs without USBGuard; fix
the rules, then reboot normally.

**Turn it off on one machine** (as a last resort, and only temporarily):

```bash
sudo systemctl disable --now usbguard
```

The next Ansible run enables it again.

## Boot and persistence

- `usbguard.service` is enabled by the Kickstart's `services` line and by Ansible, so it starts on every
  boot. The rules are files on disk, so they survive reboots.
- Until USBGuard starts, the kernel authorises devices as usual. When it starts, `PresentDevicePolicy=
  apply-policy` re-checks every connected device and de-authorises the ones the rules block. A flash drive
  plugged in during boot can appear briefly; it is removed when USBGuard starts. (Blocking from the very
  first moment would need the kernel parameter `usbcore.authorized_default=0`, which also blocks
  keyboards until USBGuard starts. Not used.)
- Rules files are `0600 root:root`; students can't read or change them. Only `root` and `wheel` can talk
  to the daemon.

## Limitations

- **Keystroke injectors.** A device that only presents HID interfaces is allowed. A malicious "keyboard"
  can type commands as the logged-in student. It can't do more than the student could (no sudo, SELinux
  `user_u`), but it can do that much. Allowing keyboards by model ID would stop it, at the cost of every
  replacement keyboard needing enrolment.
- **Devices can lie.** USBGuard decides on what a device reports. Spoofing a known vendor/product ID is
  possible. Device-level control reduces risk; it isn't proof against a determined attacker with physical
  access, who could also open the case.
- **Not USB.** Thunderbolt/USB4 PCIe tunnelling, SD card slots wired to PCIe, and FireWire aren't USB
  devices and aren't covered. Disable them in firmware if a model has them.
- **No notifications.** Students see nothing when a device is blocked.
- Enrolled rules are only as good as the review in step 4.

## Testing

| Level | Done | Result |
|---|---|---|
| Syntax | `usbguard-daemon` loaded the config and rules folder in an AlmaLinux 10.3 container | "Configuration loaded successfully" |
| Automated | `%post` and Ansible in a container: packages present, `usbguard-dbus` absent, daemon settings and rules file in place (`0600`), dconf `usb-protection` false and locked | pass |
| Automated | rule-logic simulation against real device descriptors (table above) | as expected |
| VM | — | **not done** |
| Physical | plugging real devices into an installed workstation | **not done** |

A container can't enforce USB policy (sysfs is read-only there, which is the point), so **no real device
has yet been blocked by this policy**. Before a pilot, test on real hardware: a flash drive, a phone, a USB
network adapter, a headset, a keyboard with a built-in hub, the built-in webcam before and after
enrolment, and the recovery steps.
