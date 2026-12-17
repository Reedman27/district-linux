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
#  the approved app list, Veyon, IdM/SSSD) are owned by Ansible after install.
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
services --enabled=sshd,firewalld,chronyd,dnf-automatic.timer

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

# Students do not get these
-ptyxis                           # GNOME's terminal on AlmaLinux 10
-gnome-software                   # students use Bazaar (a Flatpak) on the filtered catalog
-gnome-initial-setup              # no per-user setup wizard
-gnome-tour                       # no "welcome tour"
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

# ---------- 4. GNOME lockdown (dconf) ----------
# The dconf package's own /etc/dconf/profile/user already reads the "local"
# database, so it is NOT rewritten here (that would drop authselect's settings).
# Locked keys cannot be changed by students; every other setting stays theirs.
mkdir -p /etc/dconf/db/local.d/locks
#   disable-command-line          no Alt+F2 "run a command" box
#   user-administration-disabled  no Users panel for adding/changing accounts
#   idle-delay / lock-*           screen locks 10 minutes after the last input
#   allow-extension-installation  no GNOME extensions from extensions.gnome.org
#                                 (slide 7: curated extensions only)
cat > /etc/dconf/db/local.d/00-district-student <<'EOF'
[org/gnome/desktop/lockdown]
disable-command-line=true
user-administration-disabled=true

[org/gnome/desktop/session]
idle-delay=uint32 600

[org/gnome/desktop/screensaver]
lock-enabled=true
lock-delay=uint32 0

[org/gnome/shell]
allow-extension-installation=false
EOF
cat > /etc/dconf/db/local.d/locks/00-district-student <<'EOF'
/org/gnome/desktop/lockdown/disable-command-line
/org/gnome/desktop/lockdown/user-administration-disabled
/org/gnome/desktop/session/idle-delay
/org/gnome/desktop/screensaver/lock-enabled
/org/gnome/desktop/screensaver/lock-delay
/org/gnome/shell/allow-extension-installation
EOF
dconf update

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

for app in "${apps[@]}"; do
    flatpak install --system --noninteractive --or-update flathub "$app"
done
flatpak update --system --noninteractive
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
              /etc/district /etc/district-release /usr/local/sbin
%end
