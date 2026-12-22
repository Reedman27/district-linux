# The student Kickstart, explained

`kickstart/student.ks` installs one District Linux **student workstation**: AlmaLinux 10 (x86-64-v3),
GNOME on Wayland, SELinux enforcing, managed Firefox ESR and approved Flatpak apps. This page explains
what each part does and why, where the security boundaries really are, and what is still undecided.
The audit that led to the current version is in [audit-2026-12-17.md](audit-2026-12-17.md).

Checked against **AlmaLinux 10.3** (December 2026): Firefox **153.9 ESR**, GNOME Shell **49.5**,
Flatpak **1.18.0**, OpenSSH 9.9, selinux-policy 42.1, dnf 4.20.

> **Readiness:** the file passes `ksvalidator`, and its packages and `%post` were tested in AlmaLinux 10.3
> containers. It has **not** been installed in a VM yet. Syntax-valid ≠ installs ≠ ready for students.

## Contents

1. [Kickstart vs Ansible](#kickstart-vs-ansible)
2. [Section by section](#section-by-section)
3. [Security boundaries and what is *not* a boundary](#security-boundaries)
4. [Firefox policy](#firefox-policy)
5. [Flatpak distribution](#flatpak-distribution)
6. [SELinux decisions](#selinux-decisions)
7. [Validating and testing safely](#validating-and-testing-safely)
8. [Test results so far](#test-results-so-far)
9. [Known limitations](#known-limitations)
10. [Decisions the district still has to make](#decisions-the-district-still-has-to-make)

## Kickstart vs Ansible

**Kickstart** answers the installer's questions in advance and runs once, at install time. **Ansible**
connects to machines over SSH, again and again, and makes them match a description. So:

| Kickstart (once) | Ansible (ongoing) |
|---|---|
| disk layout, packages, bootloader + GRUB password | dconf settings and locks |
| local `itadmin` account, SSH key, `district-it` group | Firefox `policies.json` |
| SSH, firewall, SELinux baseline | the approved app list (`/etc/district/student-apps.txt`) |
| first copy of dconf, Firefox policy and app list | Veyon, IdM/SSSD enrolment, district NTP, printers |
| the Flatpak sync timer | uBlock Origin managed settings, filter/proxy settings |

The Kickstart writes a *first copy* of a few files so a fresh machine is safe before Ansible ever runs.
After that, **Ansible owns those files**: change them in Ansible, not by editing the Kickstart and
reinstalling. The Ansible playbooks don't exist yet.

## Section by section

### Installer behaviour and source
- `graphical`, `reboot --eject`, `firstboot --disable`: show progress, reboot at the end, skip the
  Initial Setup wizard.
- `cdrom`: packages come from the AlmaLinux 10 **DVD** ISO you booted. For a network install, swap in the
  commented `url` + `repo` lines; you need **both**, because GNOME and Firefox are in AppStream, not BaseOS.

### Locale, time, network
- `lang`, `keyboard`, `timezone ... --utc`: change the timezone to the district's.
- No `timesource`: chrony's default (`2.almalinux.pool.ntp.org`) is already right; a district NTP server
  would be set by Ansible.
- `network --device=link --bootproto=dhcp`: DHCP on whichever network port has a cable.

### Security baseline
- `selinux --enforcing`: SELinux on, in enforcing mode.
- `firewall --enabled --service=ssh`: firewalld on; only SSH is open inbound.

### Accounts
- `rootpw --lock`: root has **no usable password**. Consequence: emergency/rescue mode on the machine can't
  be entered (it needs root's password). IT recovers broken machines by booting install media or reimaging.
- `group --name=district-it`: the group allowed to log in over SSH.
- `itadmin`: in `wheel` (sudo) and `district-it`. Its password is only for `sudo`; SSH is key-only.
- `sshkey`: puts IT's public key in `~itadmin/.ssh/authorized_keys`.
- `student`: a local test account, no sudo. Real students will come from IdM.

### Disk and bootloader
- `zerombr` + `clearpart --all --initlabel` + `autopart --type=lvm`: **erase every disk** and let Anaconda
  lay out `/boot`, `/boot/efi`, swap, `/` and `/home` on LVM.
- `bootloader --iscrypted --password=grub.pbkdf2...`: a GRUB password (slide 7). Without it, anyone at the
  keyboard can press `e` at the boot menu, add `rd.break` or `init=/bin/bash`, and get a root shell. With it,
  editing needs the password; normal booting does not (on RHEL, GRUB passwords protect editing; confirm in the
  VM test). Make the hash with `grub2-mkpasswd-pbkdf2`.

### Desktop and services
- `xconfig --startxonboot`: boot to the graphical login (GDM). RHEL 10 has no X server; the option just sets
  the graphical boot target.
- `services --enabled=sshd,firewalld,chronyd,dnf-automatic.timer,usbguard`: Anaconda runs this after installing
  packages and **before `%post`**, so it can only enable units that packages installed. Units created in
  `%post` are enabled there with `systemctl enable`.

### `%packages`
- `@^workstation-product-environment`: AlmaLinux's Workstation (GNOME) environment.
- **No `--exclude-weakdeps`.** "Weak dependencies" are packages another package *recommends*. Skipping them
  sounds tidy, but on AlmaLinux 10.3 it removes 79 packages, including Wi-Fi firmware, AMD CPU microcode,
  driverless printing and `brltty` (braille). Mixed refurbished hardware needs those.
- Added: `firefox` (the ESR line), `flatpak`, `dnf-automatic`, `policycoreutils-python-utils` (`semanage`),
  `openssh-server`, `usbguard` + `usbguard-selinux` (USB device control), and the Dash to Dock, Apps Menu
  and Places Menu GNOME extensions (see [desktop.md](desktop.md)).
- Removed for students: `ptyxis` (terminal), `gnome-software` (students use Bazaar on the filtered catalog),
  `gnome-initial-setup`, `gnome-tour`. Checked: nothing else depends on them.
- Never installed: `usbguard-dbus` and `usbguard-notifier`. With the D-Bus bridge present, GNOME's USB
  protection adds an "allow every device" rule while the screen is unlocked
  ([usb-policy.md](usb-policy.md#gnomes-usb-protection-is-turned-off)).

### `%post` (runs inside the new system, once)
1. **SSH**: `10-district.conf` with `PermitRootLogin no`, `PasswordAuthentication no`,
   `KbdInteractiveAuthentication no`, `AllowGroups district-it`. Why `10-`: sshd keeps the **first** value
   it reads for a setting and reads drop-ins in name order, so a low number beats packaged `25-`/`40-`/`50-`
   files. (Tested: a `25-` file saying `PermitRootLogin yes` beat the old `50-district.conf`, and loses to
   `10-district.conf`.) Check on any machine with `sudo sshd -T | grep -i -e root -e allow`.
2. **Text consoles**: `NAutoVTs=0`, `ReserveVT=0` stop login prompts on Ctrl+Alt+F3..F6. Cosmetic only.
3. **SELinux logins**: see [SELinux decisions](#selinux-decisions).
4. **dconf**: `00-district-student` (locked security settings, with `locks/`) and `10-district-desktop`
   (unlocked defaults: buttons, A–Z app grid, dock) in `/etc/dconf/db/local.d/`, compiled by
   `dconf update`. The dconf package's own `/etc/dconf/profile/user` already reads `local`, so it is left
   alone. See [desktop.md](desktop.md).
   - 4a. **Tray extension**: writes `/etc/yum.repos.d/district-extras.repo` (EPEL + CRB, limited to five
     packages by `includepkgs=`) and installs `gnome-shell-extension-appindicator`. Needs network; if it
     fails, the install continues with a warning and Ansible installs it later.
   - 4b. **USBGuard**: daemon settings (default block, check present and inserted devices, IPC for `wheel`
     only) and `/etc/usbguard/rules.d/10-district-base.conf` (hubs and all-HID devices only). See
     [usb-policy.md](usb-policy.md).
5. **Firefox**: `/etc/firefox/policies/policies.json`. See [Firefox policy](#firefox-policy).
6. **Flatpak**: approved list, sync script, daily timer. See [Flatpak distribution](#flatpak-distribution).
7. **dnf-automatic**: security updates only, applied automatically daily (06:00 by the packaged timer), no
   automatic reboot.
8. `/etc/district-release`: role and build time, so IT can tell how a machine was built.
9. `restorecon`: gives every file written above its correct SELinux label.

Files written by `%post` that Ansible also manages (dconf, repo file, USB rules, Firefox policy, app list)
are byte-identical copies of `ansible/roles/*/files/`. `tests/check_kickstart_copies.py` fails if they
differ.

## Security boundaries

A **security boundary** is something a student cannot get past even if they know it is there. Hiding a
button is not one. The deck's own words: "Access controls, not hidden icons."

| Real boundary | What it stops |
|---|---|
| No sudo / not in `wheel`, root locked | changing anything outside their home directory |
| SELinux `user_u` | su/sudo/setuid programs, even with a known password |
| Root-owned files (`/etc/...`, mode 644/600) | editing Firefox policy, dconf system settings, the app list |
| dconf **locks** | changing locked GNOME settings (tested: `writable=false`) |
| Firefox enterprise policy | removing uBlock Origin, adding unapproved extensions, changing locked prefs |
| GRUB password (+ firmware password, set by hand) | booting into a root shell from the keyboard |
| SSH: keys only, `district-it` only | password guessing; students logging in remotely |
| Flatpak polkit rules | **system-wide** app installs without an admin password |

| Not a boundary (convenience only) | Why |
|---|---|
| No terminal app installed | a terminal gives no extra rights to a confined, non-admin user |
| No text consoles (`NAutoVTs=0`) | a text login is still the same student account |
| Alt+F2 disabled | same |
| Flathub filter | hides apps from the system catalog, but students can add their **own** remote (below) |

Students keep ordinary ownership of their home directory (`/home/<name>`, mode 700, RHEL's default):
`~/.config`, `~/.local` and so on are theirs, and other students can't read them.

## Firefox policy

Firefox reads `/etc/firefox/policies/policies.json` at start. The file is root-owned, so students can't
change it; Ansible will maintain it. Open `about:policies` in Firefox to see what is active and any errors.

| Policy | Why it's there |
|---|---|
| `BlockAboutConfig` | no `about:config`, so settings the policy doesn't manage can't be changed behind the UI |
| `DisableDeveloperTools` | **district decision**: stops casual tampering with pages, but hides a real learning tool. Remove it to allow DevTools |
| `DontCheckDefaultBrowser` | no "make Firefox your default?" prompt on shared lab machines |
| `Homepage` (`Locked`) | district start page. **The URL is a placeholder** |
| `ExtensionSettings` `"*": blocked` | only extensions listed by ID can be installed |
| uBlock Origin `force_installed` + `private_browsing: true` | installed automatically, can't be removed or disabled, and also runs in private windows (extensions are off there unless allowed) |
| Dark Reader, Bitwarden `allowed` | students may add them from addons.mozilla.org if they want |

Removed after the audit: `DisableAppUpdate` (AlmaLinux's Firefox has no built-in updater; DNF updates it)
and `BlockAboutProfiles` (policies apply to every profile, so a new profile is not a way around them).
Not added: a `Preferences` block. It works in ESR 153 (`"pref.name": {"Value": ..., "Status": "locked"}`),
but no district requirement needs one yet. Lock a preference only when there's a reason.

Checked: the policy validates with **0 errors** against the schema inside Firefox 153.9 itself
(`modules/policies/policies-schema.json` in `omni.ja`), and headless Firefox in an AlmaLinux 10.3 container
force-installed uBlock Origin 1.77.4, active, with private-window permission, and installed nothing else.

**Still open (pilot):** a student can turn uBlock **off for a site** from its popup, and change its filter
lists. uBlock reads managed settings from the `3rdparty` policy, for example
`"3rdparty": {"Extensions": {"uBlock0@raymondhill.net": {"toOverwrite": {"filterLists": [...]}, "disableDashboard": true}}}`
(from uBlock's own deployment wiki). Which lists, and how strict, is a district choice; test it in the pilot.

## Flatpak distribution

**System vs per-user installs.** Flatpak can install an app for **everyone** (system-wide, in
`/var/lib/flatpak`, needs admin rights) or for **one user** (`--user`, in `~/.local/share/flatpak`, needs
no rights at all, because it's just files in the user's home).

**What the deck wants** (slides 11–12): Flathub is only where IT finds software. IT reviews and tests an
app, approves it for a role, and publishes it to a **GPG-signed district repository** served only to
district machines. Students see only that.

**What the Kickstart does now (pilot stand-in):**
- `/etc/district/student-apps.txt` is the approved list (one Flathub app ID per line).
- `district-flatpak-sync` (run 5 minutes after boot and then daily, by `district-flatpak-sync.timer`):
  1. writes `/etc/district/student-apps.filter`: `deny *`, `allow runtime/*`, then `allow app/<id>/*` for each
     approved app;
  2. adds Flathub system-wide **with that filter** (or updates the filter);
  3. installs any approved app that is missing, and updates everything. If one app fails (renamed on Flathub, for
     example), the others are still handled and the service ends as failed: `journalctl -u district-flatpak-sync`.
- So the system catalog that Bazaar and `flatpak remote-ls` see contains **only approved apps** (tested:
  6 of 6 visible, nothing else). Runtimes stay visible because apps need them; they aren't apps.
- Students can't install system-wide: Flatpak's polkit rules require an admin password unless you are in
  `wheel` (checked in the shipped policy files). Students *can* run updates of already-installed apps.

**The gap (tested):** as `student`, with no password, `flatpak remote-add --user flathub ...` added the
whole of Flathub (3,574 apps) to the student's own account. The filter and polkit only cover the system
installation. The tool made for this, Flatpak's **parental controls** (malcontent), is **not available on
AlmaLinux 10**, and its Flatpak isn't built with it. Options for the district are listed under decisions.

**Bazaar.** Bazaar 0.10 is on Flathub (`io.github.kolunmi.Bazaar`; development moved to
gitlab.gnome.org/World/bazaar in August 2026). It shows what Flatpak's remotes offer, so with the filter it
should show only approved apps; **not yet tested in a desktop session**. We found no documented Bazaar
allowlist, and none is assumed. Whether Bazaar lets a student install to their user installation, or open
`.flatpakref` files from the web, is also untested.

**Updates.** Approved apps update daily straight from Flathub, so updates are **not** tested by IT first, as
slide 12 step 6 wants. That only becomes possible with the district repository (deck Phase 3).

**Path to the deck's design:** host a Flatpak repository on a district server, sign it with a district GPG
key (`flatpak build-update-repo --gpg-sign=KEYID`), copy approved apps into it from Flathub after review
(`flatpak build-commit-from` is the documented tool for importing builds into another repo), and give
machines a `.flatpakrepo` file in `/etc/flatpak/remotes.d/` instead of Flathub. Then the sync script only
changes its remote name.

## SELinux decisions

SELinux labels every process and file and checks each access against a policy, **on top of** normal Unix
permissions. Each Linux login is mapped to an **SELinux user**:

| SELinux user | Used for | Can |
|---|---|---|
| `unconfined_u` | default on RHEL; here only `itadmin` and `root` | anything Unix permissions allow |
| `user_u` | here: everyone else (`__default__`) | desktop and network; **no** su/sudo/setuid programs |
| `staff_u` | an option for IT later | like user_u, plus sudo into an admin role |

`semanage login -m -s user_u -r s0 __default__` maps every login without its own entry to `user_u`;
`-a -s unconfined_u -r s0-s0:c0.c1023 itadmin` keeps the admin unconfined so sudo works. Tested in a
container: `semanage login -l` shows exactly these.

**Not yet tested:** whether GNOME 49 and every Flatpak app work fully as `user_u`. That is the first pilot
test. If something breaks, **find the denial and fix it with policy**, never by turning SELinux off:

```bash
sudo ausearch -m avc,user_avc -ts today -i     # what was denied, readable
sudo ausearch -m avc,user_avc -ts today -i | audit2why   # why
sudo semodule -DB    # temporarily show "dontaudit" (normally silent) denials; undo with: sudo semodule -B
id -Z                # run as the student: should start with user_u
```

**With IdM later:** SSSD applies IdM's **SELinux user maps** at login. Create the same mapping in IdM
(`ipa selinuxusermap-add ... --selinuxuser user_u:s0`) for the student group, or IdM logins may arrive
unconfined.

**Possible extra control (pilot test, not enabled):** the `user_exec_content` boolean controls whether
`user_u` may run programs from home and `/tmp`. Turning it off might also stop per-user Flatpaks from running,
but might break other things. Test before relying on it.

## Validating and testing safely

**Never** boot this Kickstart on a machine whose disks hold anything you want: it erases every disk.

1. Fill in the four `REPLACE_ME` values in a **copy** that you don't commit (hashes are not secrets the way
   passwords are, but keep them out of Git anyway):
   ```bash
   openssl passwd -6            # itadmin, then student
   grub2-mkpasswd-pbkdf2        # GRUB; paste the whole grub.pbkdf2.sha512... string
   cat ~/.ssh/id_ed25519.pub    # IT's public key
   ```
2. Validate: `ksvalidator -v RHEL10 student.ks` (pykickstart). No output after "Checking..." means valid.
3. Install in a **VM** (needs ~4 GB RAM for the VM, 25+ GB disk): virt-manager/GNOME Boxes with the
   AlmaLinux 10 DVD ISO, and `inst.ks=http://<host>:8000/student.ks` on the boot line (serve the folder with
   `python3 -m http.server 8000`).
4. In the VM, check:
   - `sudo sshd -T | grep -i -e permitroot -e allowgroups` → `no`, `district-it`
   - `semanage login -l`; log in as student, `id -Z` → `user_u:...`
   - `systemctl list-timers` → `dnf-automatic.timer`, `district-flatpak-sync.timer`
   - `sudo usbguard list-devices` → keyboard/mouse/hubs `allow`, everything else `block`; plug in a flash
     drive and a phone: nothing happens on the desktop, and they show as `block`
   - as student: dock at the bottom, tray icon when Bitwarden runs, minimise/maximise buttons, A–Z app grid;
     `gnome-extensions list --enabled` shows five extensions
   - `flatpak list --system --app` → the six apps (after the first sync); `journalctl -u district-flatpak-sync`
   - Firefox → `about:policies` (no errors), `about:addons` (uBlock, can't remove)
   - GRUB menu: `e` asks for a password; normal boot doesn't
   - as student: open every app, then `sudo ausearch -m avc -ts today -i` as itadmin
   - as student: try `flatpak remote-add --user ...` (expected to work: the known gap)
5. Look at `/root/ks-post.log` for any `%post` errors.

## Test results so far

Run on 2026-12-17 on a Fedora development machine (no hypervisor; 5 GB RAM, so no VM):

| Check | Result |
|---|---|
| `ksvalidator -v RHEL10` | pass |
| `bash -n` on `%post` and the sync script | pass |
| Policy JSON vs Firefox 153.9's own schema | 0 errors (a deliberately broken policy gave 3) |
| Package set resolves in AlmaLinux 10.3 (with the 4 exclusions) | pass, 1,115 packages |
| `%post` in an AlmaLinux 10.3 container with the real packages | exit 0 |
| `sshd -t` / `sshd -T` with a hostile `25-` drop-in present | district settings win |
| `semanage login -l` | `__default__ → user_u s0`, `itadmin → unconfined_u` |
| dconf as `student` | locked keys `writable=false`; wallpaper still writable; authselect settings kept |
| `systemd-analyze verify` on both units | pass; timer enabled |
| Headless Firefox 153.9 with the policy | only uBlock installed, active, private-window permission |
| `district-flatpak-sync` run twice (test app) | both exit 0; 2nd run "Nothing to update" |
| Filter with the real list | exactly the 6 approved apps visible |
| Student per-user remote | **works without a password** (known gap) |
| `tests/validate.sh` (ksvalidator, `bash -n`, JSON, units, Ansible syntax, Kickstart = Ansible copies) | all 7 pass; drift check fails when a copy is changed (negative test) |
| New `%post` (with USBGuard, dconf desktop, tray repo) in a fresh AlmaLinux 10.3 container | exit 0; AppIndicator installed from the limited repo |
| `district-extras.repo` | only the 5 intended packages visible |
| dconf as `student`, desktop keys | 9 security keys `writable=false`; button layout, A–Z grid, favourites, dock keys writable with district values |
| USBGuard config | daemon loads config and rules folder; rules file `0600`; `usbguard-dbus` absent |
| USB rule logic vs real device descriptors (simulation) | keyboards/mice/hubs allowed; storage, phones, NICs, webcam, Bluetooth, headset, keyboard+storage blocked |
| Ansible playbook, twice, on the Kickstarted container and on a plain one | 0 failures; 2nd run `changed=0` |
| USB enforcement with real devices | **not done** (containers can't) |
| Full install in a VM, GNOME login, SELinux in a real session, GRUB password, polkit prompts | **not done** |

## Known limitations

- **Never installed in a VM.** Anaconda's ordering, the GRUB password, real SELinux sessions, polkit
  prompts and USBGuard on real devices are untested.
- USB devices that present only keyboard/mouse interfaces are allowed, including keystroke injectors.
- Built-in webcams and Bluetooth are blocked until each computer model is enrolled.
- Students can install Flatpaks to their own account (no parental controls on AlmaLinux 10).
- App updates are not tested by IT before they arrive (needs the district repository).
- uBlock Origin can be paused per site, and its lists changed, by students.
- GNOME 49 and Flatpak apps as `user_u`: untested.
- Placeholders: Firefox homepage, timezone, hostname.
- No disk encryption: a stolen laptop's local files (mostly cloud-stored per slide 16) are readable.
- No web filter configured (CIPA, slide 17): it's either a network filter or a Firefox `Proxy` policy, still
  to be chosen.

## Decisions the district still has to make

1. **Per-user Flatpak installs.** Accept them for the pilot (apps live only in that student's account), or
   test a control: SELinux `user_exec_content=off` for `user_u`, mounting `/home` with `noexec`, or
   `fapolicyd` (in AlmaLinux 10). Each can break things; test in the pilot.
2. **Self-service vs preinstalled.** Today IT preinstalls every approved app. For students to install approved
   apps themselves from Bazaar, a polkit rule would have to let students install system-wide, safe only
   because of the filter. Not done without a decision.
3. **District Flatpak repository** (deck Phase 3): server, GPG key owner, review workflow.
4. **Bitwarden** server: bitwarden.com accounts or the district's Vaultwarden; and update the deck, which
   still says staff only.
5. **App list.** Bazaar, GIMP, VLC and Audacity were implementation picks, not deck decisions.
6. **Firefox:** homepage URL; DevTools on or off; uBlock filter lists and lockdown level; private browsing
   allowed or not; dictionaries/language packs (currently blocked by `"*": blocked`); search suggestions.
7. **Web filter** for CIPA (network or Firefox proxy).
8. **Reboot policy** for security updates (`reboot = never` today).
9. **SSH source restriction**: allow SSH only from IT's network (firewalld rich rule, via Ansible).
10. **Disk encryption** for laptops (LUKS + TPM via clevis would avoid a boot passphrase).
11. **IT confinement**: keep `itadmin` unconfined, or move IT to `staff_u` with sudo into an admin role.
