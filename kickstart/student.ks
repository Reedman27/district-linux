# =====================================================================
#  District Linux Initiative: STUDENT workstation
#  AlmaLinux 10 (x86-64-v3) + GNOME on Wayland, regular (non-Atomic) install
#
#  Syntax target: RHEL10 handler in pykickstart (what Anaconda on AlmaLinux 10 reads).
#  Check it before every use:   ksvalidator -v RHEL10 student.ks
#
#  !!! THIS ERASES EVERY DISK IN THE MACHINE (zerombr + clearpart --all). !!!
#  Test in a virtual machine first.
#
#  Before the first install, replace the three REPLACE_ME values below:
#    1. student password hash   (openssl passwd -6)
#    2. itadmin password hash   (openssl passwd -6)
#    3. itadmin SSH public key  (cat ~/.ssh/id_ed25519.pub on the IT machine)
#
#  Kickstart only builds the baseline. Ongoing settings (more dconf locks,
#  Firefox policy changes, app list changes, Veyon, IdM/SSSD) belong in Ansible.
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
timesource --ntp-pool=2.almalinux.pool.ntp.org

# ---------- Network ----------
# DHCP on whichever interface has a cable. Ansible can rename the host later.
network --bootproto=dhcp --device=link --activate --onboot=on --hostname=student-ws

# ---------- Security baseline ----------
selinux --enforcing
firewall --enabled --service=ssh          # only SSH (for IT) is open inbound

# ---------- Accounts ----------
# No root password at all: IT gets in as "itadmin" over SSH and uses sudo.
rootpw --lock

# IT account: wheel = sudo rights. Key-only SSH (password login is turned off in %post).
user --name=itadmin --gecos="District IT" --groups=wheel --iscrypted --password=REPLACE_ME_ITADMIN_SHA512_HASH
sshkey --username=itadmin "REPLACE_ME_ITADMIN_SSH_PUBLIC_KEY"

# Local test student. Not in wheel, so no sudo. Real students come from IdM later.
user --name=student --gecos="Student" --iscrypted --password=REPLACE_ME_STUDENT_SHA512_HASH

# ---------- Disk ----------
zerombr
clearpart --all --initlabel
autopart --type=lvm                       # Anaconda picks /boot, /boot/efi, swap, /, /home
bootloader --timeout=1                    # boot menu shows for 1 second

# ---------- Desktop ----------
xconfig --startxonboot                    # boot straight to the GNOME login screen

# ---------- Services ----------
services --enabled=sshd,firewalld,chronyd,dnf-automatic.timer

# =====================================================================
%packages --exclude-weakdeps
@^workstation-product-environment

# District additions
firefox                           # the RHEL/AlmaLinux firefox package is the ESR line
flatpak
dnf-automatic                     # unattended security updates
policycoreutils-python-utils       # provides semanage, used in %post
openssh-server

# Students do not get these
-ptyxis                           # GNOME's terminal on AlmaLinux 10
-gnome-software                   # students use Bazaar instead (installed as a Flatpak)
-gnome-initial-setup              # no per-user setup wizard
-gnome-tour                       # no "welcome tour"
%end

# =====================================================================
%post --log=/root/ks-post.log
set -x

# ---------- 1. SSH: keys only, IT account only ----------
cat > /etc/ssh/sshd_config.d/50-district.conf <<'EOF'
PermitRootLogin no
PasswordAuthentication no
KbdInteractiveAuthentication no
AllowUsers itadmin
EOF
chmod 600 /etc/ssh/sshd_config.d/50-district.conf

# ---------- 2. No text consoles on Ctrl+Alt+F2..F6 ----------
# Students get nothing behind the usual VT keys. IT uses SSH.
# (This hides consoles; the real boundary is: no sudo, no root password, SELinux.)
mkdir -p /etc/systemd/logind.conf.d
cat > /etc/systemd/logind.conf.d/50-district.conf <<'EOF'
[Login]
NAutoVTs=0
ReserveVT=0
EOF

# ---------- 3. SELinux: confine every normal account ----------
# user_u = can log in to the desktop, cannot su/sudo or run setuid programs.
# itadmin stays unconfined so sudo works.
# TEST THIS FIRST: if Flatpak apps fail to start as "student", comment out these two lines.
semanage login -m -s user_u -r s0 __default__
semanage login -a -s unconfined_u -r s0-s0:c0.c1023 itadmin

# ---------- 4. GNOME lockdown (dconf) ----------
cat > /etc/dconf/profile/user <<'EOF'
user-db:user
system-db:local
EOF
mkdir -p /etc/dconf/db/local.d/locks
cat > /etc/dconf/db/local.d/00-district-student <<'EOF'
[org/gnome/desktop/lockdown]
disable-command-line=true
user-administration-disabled=true

[org/gnome/desktop/session]
idle-delay=uint32 600

[org/gnome/desktop/screensaver]
lock-enabled=true
lock-delay=uint32 0
EOF
cat > /etc/dconf/db/local.d/locks/00-district-student <<'EOF'
/org/gnome/desktop/lockdown/disable-command-line
/org/gnome/desktop/lockdown/user-administration-disabled
/org/gnome/desktop/session/idle-delay
/org/gnome/desktop/screensaver/lock-enabled
/org/gnome/desktop/screensaver/lock-delay
EOF
dconf update

# ---------- 5. Firefox ESR: district-managed policy ----------
# Students cannot change locked settings or remove uBlock Origin.
# Check it in Firefox at about:policies.
mkdir -p /etc/firefox/policies
cat > /etc/firefox/policies/policies.json <<'EOF'
{
  "policies": {
    "DisableAppUpdate": true,
    "BlockAboutConfig": true,
    "BlockAboutProfiles": true,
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
        "install_url": "https://addons.mozilla.org/firefox/downloads/latest/ublock-origin/latest.xpi"
      },
      "addon@darkreader.org": {
        "installation_mode": "allowed",
        "install_url": "https://addons.mozilla.org/firefox/downloads/latest/darkreader/latest.xpi"
      }
    }
  }
}
EOF
chmod 644 /etc/firefox/policies/policies.json

# ---------- 6. Approved student apps (Flatpak, from Flathub) ----------
# Installed system-wide on the first boot, when the network is up.
# Students cannot install system-wide Flatpaks themselves: Flatpak's polkit
# rule asks for an admin password unless the user is in wheel.
mkdir -p /etc/district /var/lib/district
cat > /etc/district/student-apps.txt <<'EOF'
# One Flathub app ID per line. Edit with Ansible later.
io.github.kolunmi.Bazaar
org.libreoffice.LibreOffice
com.bitwarden.desktop
org.gimp.GIMP
org.videolan.VLC
org.audacityteam.Audacity
EOF

cat > /usr/local/sbin/district-apps <<'EOF'
#!/bin/bash
# Add Flathub and install every app in /etc/district/student-apps.txt (system-wide).
set -euo pipefail
flatpak remote-add --system --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
grep -Ev '^\s*(#|$)' /etc/district/student-apps.txt | while read -r app; do
    flatpak install --system --noninteractive -y flathub "$app"
done
touch /var/lib/district/apps-installed
EOF
chmod 755 /usr/local/sbin/district-apps

cat > /etc/systemd/system/district-apps.service <<'EOF'
[Unit]
Description=Install district-approved student Flatpaks
Wants=network-online.target
After=network-online.target
ConditionPathExists=!/var/lib/district/apps-installed

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/district-apps
Restart=on-failure
RestartSec=60

[Install]
WantedBy=multi-user.target
EOF
systemctl enable district-apps.service

# ---------- 7. Automatic security updates ----------
sed -i -e 's/^upgrade_type *=.*/upgrade_type = security/' \
       -e 's/^apply_updates *=.*/apply_updates = yes/' /etc/dnf/automatic.conf

# ---------- 8. Record what built this machine ----------
cat > /etc/district-release <<'EOF'
DISTRICT_ROLE=student
DISTRICT_KICKSTART=student.ks
EOF
date -u +"BUILT=%Y-%m-%dT%H:%M:%SZ" >> /etc/district-release
%end
