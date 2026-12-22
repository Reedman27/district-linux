# =====================================================================
#  District Linux Initiative: STUDENT workstation
#  AlmaLinux 10 (x86-64-v3) + GNOME on Wayland, regular (non-Atomic) install
#
#  Syntax target: RHEL10 handler in pykickstart (what Anaconda on AlmaLinux 10 reads).
#  Check it before every use:   ksvalidator -v RHEL10 student.ks
#  Checked against AlmaLinux 10.3: Firefox 153 ESR, GNOME 49, Flatpak 1.18.
#  Explained section by section in docs/student-kickstart.md.
#
#  !!! THIS ERASES EVERY DISK IN THE MACHINE (zerombr + clearpart --all). !!!
#  Test in a virtual machine first.
#
#  Before the first install, replace the four REPLACE_ME values below:
#    1. itadmin password hash   (openssl passwd -6)          - needed for sudo
#    2. itadmin SSH public key  (cat ~/.ssh/id_ed25519.pub on the IT machine)
#    3. student password hash   (openssl passwd -6)
#    4. GRUB password hash      (grub2-mkpasswd-pbkdf2, on any AlmaLinux/Fedora machine)
#
#  Kickstart only builds the baseline. Ongoing settings (dconf, Firefox policy,
#  the approved app list, USB rules, Veyon, IdM/SSSD) are owned by Ansible after
#  install. Files written below are byte-identical copies of ansible/roles/*/files;
#  tests/validate.sh fails if they drift apart.
# =====================================================================

# ---------- Installer behaviour ----------
graphical                       # show progress on screen (use "text" for serial/VM consoles)
reboot --eject                  # reboot and eject the ISO when finished
firstboot --disable             # skip the Initial Setup wizard after the first boot

# ---------- Installation source ----------
# Boot from the AlmaLinux 10 DVD ISO: packages come from the DVD.
cdrom
# Network install instead (boot ISO / PXE): comment out "cdrom" and use these.
# url  --url="https://repo.almalinux.org/almalinux/10/BaseOS/x86_64/os/"
# repo --name="AppStream" --baseurl="https://repo.almalinux.org/almalinux/10/AppStream/x86_64/os/"

# ---------- Locale and time ----------
lang en_US.UTF-8
keyboard --vckeymap=us --xlayouts='us'
timezone America/New_York --utc           # change to the district's timezone
# NTP: AlmaLinux's chrony already uses 2.almalinux.pool.ntp.org. A district NTP
# server, if there is one, is set later by Ansible.

# ---------- Network ----------
# DHCP on whichever interface has a cable. Ansible can rename the host later.
network --bootproto=dhcp --device=link --activate --onboot=on --hostname=student-ws

# ---------- Security baseline ----------
selinux --enforcing
firewall --enabled --service=ssh          # only SSH (for IT) is open inbound

# ---------- Accounts ----------
# No root password at all: IT gets in as "itadmin" over SSH and uses sudo.
# Side effect: emergency/rescue mode can't be entered on the machine itself;
# IT recovers a broken machine by booting install media (or reimaging).
rootpw --lock

# Only members of district-it may log in over SSH (see %post). Later, IdM
# provides a group with the same name for each IT person's own account.
group --name=district-it

# IT account: wheel = sudo rights. Key-only SSH (password login is turned off in %post);
# the password is for sudo.
user --name=itadmin --gecos="District IT" --groups=wheel,district-it --iscrypted --password=REPLACE_ME_ITADMIN_SHA512_HASH
sshkey --username=itadmin "REPLACE_ME_ITADMIN_SSH_PUBLIC_KEY"

# Local test student. Not in wheel, so no sudo. Real students come from IdM later.
user --name=student --gecos="Student" --iscrypted --password=REPLACE_ME_STUDENT_SHA512_HASH

# ---------- Disk ----------
zerombr
clearpart --all --initlabel
autopart --type=lvm                       # Anaconda picks /boot, /boot/efi, swap, /, /home
# GRUB password (deck slide 7). It protects *editing* boot entries, which would
# otherwise give anyone at the keyboard a root shell (e.g. adding rd.break).
# Normal booting does not ask for it. Set the firmware (BIOS/UEFI) password by hand.
bootloader --timeout=1 --iscrypted --password=grub.pbkdf2.sha512.10000.REPLACE_ME_GRUB_PBKDF2_HASH

# ---------- Desktop ----------
xconfig --startxonboot                    # boot straight to the GNOME login screen

# ---------- Services ----------
services --enabled=sshd,firewalld,chronyd,dnf-automatic.timer,usbguard

# =====================================================================
# No --exclude-weakdeps: on AlmaLinux 10.3 it drops 79 packages, including Wi-Fi
# firmware, AMD CPU microcode, driverless printing and brltty (braille).
%packages
@^workstation-product-environment

# District additions
firefox                           # the RHEL/AlmaLinux firefox package is the ESR line
flatpak
dnf-automatic                     # unattended security updates
policycoreutils-python-utils       # provides semanage, used in %post
openssh-server
usbguard                          # USB device control (see %post section 4b)
usbguard-selinux
gnome-shell-extension-dash-to-dock   # dock
gnome-shell-extension-apps-menu      # categorized "Applications" menu
gnome-shell-extension-places-menu    # "Places" menu (Home, Documents, ...)
# The tray extension (AppIndicator) comes from EPEL; installed in %post.

# Students do not get these
-ptyxis                           # GNOME's terminal on AlmaLinux 10
-gnome-software                   # students use Bazaar (a Flatpak) on the filtered catalog
-gnome-initial-setup              # no per-user setup wizard
-gnome-tour                       # no "welcome tour"
-usbguard-dbus                    # GNOME would use it to allow every USB device
-usbguard-notifier
%end

# =====================================================================
%post --log=/root/ks-post.log
set -x

# ---------- 1. SSH: keys only, IT group only ----------
# sshd keeps the FIRST value it reads for each setting, and reads the files in
# sshd_config.d in name order. "10-" sorts before the packaged 25-/40-/50- files,
# so these settings win. Check on a machine with:  sudo sshd -T | grep -i -e root -e allow
cat > /etc/ssh/sshd_config.d/10-district.conf <<'EOF'
PermitRootLogin no
PasswordAuthentication no
KbdInteractiveAuthentication no
AllowGroups district-it
EOF
chmod 600 /etc/ssh/sshd_config.d/10-district.conf

# ---------- 2. No text consoles on Ctrl+Alt+F3..F6 ----------
# Cosmetic, NOT a security control: a student who reached a text login would
# still be a student. The real boundaries are no sudo, no root password,
# SELinux and the GRUB password. This just keeps a lab tidy.
mkdir -p /etc/systemd/logind.conf.d
cat > /etc/systemd/logind.conf.d/50-district.conf <<'EOF'
[Login]
NAutoVTs=0
ReserveVT=0
EOF

# ---------- 3. SELinux: confine every normal account (deck slides 7-8) ----------
# __default__ = every login without its own mapping -> user_u: desktop and network
# yes, su/sudo/setuid no. itadmin stays unconfined_u so sudo works.
# PILOT TEST: log in as "student", run every approved app, then on the machine:
#   sudo ausearch -m avc,user_avc -ts today -i
# Fix denials with policy (booleans or a module), never by setting permissive.
# With IdM later: SSSD applies IdM's SELinux user maps at login, so create the
# same mapping in IdM (ipa selinuxusermap-add ... --selinuxuser user_u:s0).
semanage login -m -s user_u -r s0 __default__
semanage login -a -s unconfined_u -r s0-s0:c0.c1023 itadmin

# ---------- 4. GNOME settings (dconf) ----------
# The dconf package's own /etc/dconf/profile/user already reads the "local"
# database, so it is NOT rewritten here (that would drop authselect's settings).
# 00-district-student: locked settings (security). 10-district-desktop: defaults
# students may change (dock, buttons, A-Z app grid). See docs/desktop.md.
mkdir -p /etc/dconf/db/local.d/locks
cat > /etc/dconf/db/local.d/00-district-student <<'EOF'
# District Linux: settings students may NOT change (each key is locked in
# locks/00-district-student). Everything else on the desktop is theirs.

[org/gnome/desktop/lockdown]
# no Alt+F2 "run a command" box; no Users panel for managing accounts
disable-command-line=true
user-administration-disabled=true

[org/gnome/desktop/session]
# screen locks 10 minutes after the last input
idle-delay=uint32 600

[org/gnome/desktop/screensaver]
lock-enabled=true
lock-delay=uint32 0

[org/gnome/desktop/privacy]
# GNOME's own USB protection would add an "allow everything" USBGuard rule
# while the screen is unlocked. The district USBGuard policy is used instead.
usb-protection=false

[org/gnome/shell]
# Only these system-installed extensions run; students can't add others.
allow-extension-installation=false
disable-user-extensions=false
enabled-extensions=['dash-to-dock@micxgx.gmail.com', 'appindicatorsupport@rgcjonas.gmail.com', 'apps-menu@gnome-shell-extensions.gcampax.github.com', 'places-menu@gnome-shell-extensions.gcampax.github.com', 'background-logo@fedorahosted.org']
EOF
cat > /etc/dconf/db/local.d/locks/00-district-student <<'EOF'
/org/gnome/desktop/lockdown/disable-command-line
/org/gnome/desktop/lockdown/user-administration-disabled
/org/gnome/desktop/session/idle-delay
/org/gnome/desktop/screensaver/lock-enabled
/org/gnome/desktop/screensaver/lock-delay
/org/gnome/desktop/privacy/usb-protection
/org/gnome/shell/allow-extension-installation
/org/gnome/shell/disable-user-extensions
/org/gnome/shell/enabled-extensions
EOF
cat > /etc/dconf/db/local.d/10-district-desktop <<'EOF'
# District Linux: desktop DEFAULTS. Not locked: students can change any of
# these, and a student's own choice wins over the default.

[org/gnome/desktop/wm/preferences]
# minimize and maximize buttons, as on most desktops
button-layout=':minimize,maximize,close'

[org/gnome/shell]
# No saved app grid layout: GNOME then sorts every app by name (A-Z).
app-picker-layout=@aa{sv} []
favorite-apps=['firefox.desktop', 'org.gnome.Nautilus.desktop', 'org.libreoffice.LibreOffice.desktop', 'io.github.kolunmi.Bazaar.desktop', 'com.bitwarden.desktop.desktop', 'org.gnome.TextEditor.desktop', 'org.gnome.Calculator.desktop']

[org/gnome/shell/extensions/dash-to-dock]
# start on the desktop, not in the Activities overview
disable-overview-on-startup=true
# USB storage is blocked, so don't show drive icons on the dock
show-mounts=false
EOF
dconf update

# ---------- 4a. Tray extension from a limited EPEL/CRB repo ----------
# Wayland apps (Bitwarden and other Electron apps) show tray icons through
# StatusNotifierItem; only the AppIndicator extension supports that. It is in
# EPEL, and needs two libraries from CRB. This repo file exposes only those
# five packages. Needs network during install; if it fails, Ansible installs it.
cat > /etc/yum.repos.d/district-extras.repo <<'EOF'
# District Linux: two tightly limited extra repositories, for the GNOME tray
# extension only (AppIndicator, from EPEL) and the two libraries it needs
# (from AlmaLinux's own CRB repository). "includepkgs" means dnf sees nothing
# else from either repository. EPEL key fingerprint, as published by Fedora:
# 7D8D 15CB FC4E 6268 8591 FB26 33D9 8517 E37E D158

[district-epel]
name=EPEL 10 (district: tray extension only)
metalink=https://mirrors.fedoraproject.org/metalink?repo=epel-$releasever&arch=$basearch
gpgcheck=1
gpgkey=https://dl.fedoraproject.org/pub/epel/RPM-GPG-KEY-EPEL-10
enabled=1
includepkgs=gnome-shell-extension-appindicator libappindicator-gtk3 libindicator-gtk3

[district-crb]
name=AlmaLinux $releasever CRB (district: tray extension libraries only)
mirrorlist=https://mirrors.almalinux.org/mirrorlist/$releasever/crb
gpgcheck=1
gpgkey=file:///etc/pki/rpm-gpg/RPM-GPG-KEY-AlmaLinux-10
enabled=1
includepkgs=libdbusmenu libdbusmenu-gtk3
EOF
dnf -y install gnome-shell-extension-appindicator || echo "WARNING: tray extension not installed; run Ansible"

# ---------- 4b. USB device control (USBGuard) ----------
# Default deny: only hubs and pure keyboards/mice are allowed; everything else
# (flash drives, phones, network adapters, cameras...) is blocked at the device
# level, before any driver binds. Enrolled hardware: rules.d/50-model-*.conf.
# Recovery if a needed device is blocked: docs/usb-policy.md.
sed -i -e 's/^ImplicitPolicyTarget=.*/ImplicitPolicyTarget=block/' \
       -e 's/^PresentDevicePolicy=.*/PresentDevicePolicy=apply-policy/' \
       -e 's/^PresentControllerPolicy=.*/PresentControllerPolicy=keep/' \
       -e 's/^InsertedDevicePolicy=.*/InsertedDevicePolicy=apply-policy/' \
       -e 's/^IPCAllowedUsers=.*/IPCAllowedUsers=root/' \
       -e 's/^IPCAllowedGroups=.*/IPCAllowedGroups=wheel/' /etc/usbguard/usbguard-daemon.conf
cat > /etc/usbguard/rules.d/10-district-base.conf <<'EOF'
# District Linux: base USB policy for student workstations.
# USBGuard checks rules from top to bottom and the first match decides.
# A device that matches no rule is blocked (ImplicitPolicyTarget=block).
#
# Interface classes: 03 = HID (keyboards, mice), 09 = hub, 08 = storage,
# 06 = still image/MTP (phones, cameras), 0e = video, e0 = Bluetooth,
# ff = vendor-specific (USB network adapters, phones, many dongles).

# Hubs, including the hubs inside docks, monitors and keyboards. A hub only
# connects other devices; each of those is checked by these rules separately.
allow with-interface match-all { 09:*:* }

# Keyboards and mice: allowed only if EVERY interface is HID. "match-all"
# means a device that also has a storage, network, audio or vendor interface
# (for example a "keyboard" hiding a flash drive) is blocked as a whole.
allow with-interface match-all { 03:*:* }

# Hardware the district enrolled per computer model (built-in cameras,
# Bluetooth, card readers) lives in 50-model-*.conf files next to this one.
EOF
chmod 600 /etc/usbguard/rules.d/10-district-base.conf

# ---------- 5. Firefox ESR: district-managed policy ----------
# Root-owned, world-readable (644): Firefox reads it, students can't edit it.
# Check it in Firefox at about:policies. Why each policy is here:
#   BlockAboutConfig         no about:config, so unmanaged prefs can't be changed
#   DisableDeveloperTools    district decision (see docs); remove to allow DevTools
#   DontCheckDefaultBrowser  no "make Firefox default?" prompt in shared labs
#   Homepage (Locked)        district start page; URL is a placeholder
#   ExtensionSettings        "*" blocked = only listed extensions can be added;
#                            uBlock Origin forced on, also in private windows;
#                            Dark Reader and Bitwarden optional for students.
# (No DisableAppUpdate: AlmaLinux's Firefox has no updater; DNF updates it.)
mkdir -p /etc/firefox/policies
cat > /etc/firefox/policies/policies.json <<'EOF'
{
  "policies": {
    "BlockAboutConfig": true,
    "DisableDeveloperTools": true,
    "DontCheckDefaultBrowser": true,
    "Homepage": {
      "URL": "https://www.google.com",
      "Locked": true,
      "StartPage": "homepage"
    },
    "ExtensionSettings": {
      "*": {
        "installation_mode": "blocked",
        "blocked_install_message": "Ask district IT to approve this extension."
      },
      "uBlock0@raymondhill.net": {
        "installation_mode": "force_installed",
        "install_url": "https://addons.mozilla.org/firefox/downloads/latest/ublock-origin/latest.xpi",
        "private_browsing": true
      },
      "addon@darkreader.org": {
        "installation_mode": "allowed"
      },
      "{446900e4-71c2-419f-a6a7-df9c091e268b}": {
        "installation_mode": "allowed"
      }
    }
  }
}
EOF
chmod 644 /etc/firefox/policies/policies.json

# ---------- 6. Approved student apps (Flatpak) ----------
# Pilot stand-in for the deck's district repository (slide 11): Flathub is the
# upstream, but the system Flathub remote gets a FILTER built from the approved
# list, so Bazaar and `flatpak remote-ls` only show approved apps.
# A daily timer installs anything newly approved and updates installed apps.
# Students can't install system-wide (Flatpak's polkit rules want an admin
# password unless the user is in wheel). LIMIT: per-user (--user) installs need
# no permission at all; that is an open decision, see docs/student-kickstart.md.
mkdir -p /etc/district
cat > /etc/district/student-apps.txt <<'EOF'
# Approved student apps: one Flathub app ID per line. Owned by Ansible.
io.github.kolunmi.Bazaar
org.libreoffice.LibreOffice
com.bitwarden.desktop
org.gimp.GIMP
org.videolan.VLC
org.audacityteam.Audacity
EOF

cat > /usr/local/sbin/district-flatpak-sync <<'EOF'
#!/bin/bash
# Make the system-wide Flatpaks match /etc/district/student-apps.txt.
set -euo pipefail
list=/etc/district/student-apps.txt
filter=/etc/district/student-apps.filter
mapfile -t apps < <(grep -Ev '^[[:space:]]*(#|$)' "$list")

# Filter: hide every app except the approved ones. Runtimes stay visible
# because apps need them (they are libraries, not apps a student launches).
{
    echo "deny *"
    echo "allow runtime/*"
    for app in "${apps[@]}"; do echo "allow app/$app/*"; done
} > "$filter.new"
mv "$filter.new" "$filter"

flatpak remote-add --system --if-not-exists --filter="$filter" \
    flathub https://dl.flathub.org/repo/flathub.flatpakrepo
flatpak remote-modify --system --filter="$filter" flathub

# One app that fails (renamed or removed on Flathub, say) must not stop the rest
# from getting their updates. The service still ends as failed, so IT sees it.
failed=0
for app in "${apps[@]}"; do
    flatpak install --system --noninteractive --or-update flathub "$app" \
        || { echo "district-flatpak-sync: could not install or update $app" >&2; failed=1; }
done
flatpak update --system --noninteractive || failed=1
exit "$failed"
EOF
chmod 755 /usr/local/sbin/district-flatpak-sync

cat > /etc/systemd/system/district-flatpak-sync.service <<'EOF'
[Unit]
Description=Install and update district-approved Flatpaks
Wants=network-online.target
After=network-online.target

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/district-flatpak-sync
EOF

cat > /etc/systemd/system/district-flatpak-sync.timer <<'EOF'
[Unit]
Description=Daily sync of district-approved Flatpaks

[Timer]
OnBootSec=5min
OnCalendar=daily
RandomizedDelaySec=1h
Persistent=true

[Install]
WantedBy=timers.target
EOF
systemctl enable district-flatpak-sync.timer

# ---------- 7. Automatic security updates (RPMs) ----------
# dnf-automatic.timer is enabled by the "services" line above. It installs
# security errata only; AlmaLinux publishes them as ALSA advisories.
# Its reboot setting stays "never": kernel/glibc fixes wait for the next
# reboot until the district picks a reboot policy.
sed -i -e 's/^upgrade_type *=.*/upgrade_type = security/' \
       -e 's/^apply_updates *=.*/apply_updates = yes/' /etc/dnf/automatic.conf

# ---------- 8. Record what built this machine ----------
cat > /etc/district-release <<'EOF'
DISTRICT_ROLE=student
DISTRICT_KICKSTART=student.ks
EOF
date -u +"BUILT=%Y-%m-%dT%H:%M:%SZ" >> /etc/district-release

# ---------- 9. Correct SELinux labels on everything written above ----------
restorecon -R /etc/ssh/sshd_config.d /etc/systemd /etc/dconf /etc/firefox \
              /etc/district /etc/district-release /usr/local/sbin \
              /etc/usbguard /etc/yum.repos.d
%end
