# Third-party notices

District Linux's own files (Kickstart, Ansible roles, scripts, rules, documentation) are
GPL-3.0-or-later, © 2026 Reedman27.

**This repository does not bundle third-party software.** The Kickstart and Ansible roles tell a computer
to download and install software from its publishers' repositories. Each package comes with its own
license, installed with it (see `/usr/share/licenses/` on an installed machine, or `rpm -qi PACKAGE`).

Software the configuration installs or refers to, for information:

| Software | Source | License (as packaged) |
|---|---|---|
| AlmaLinux OS 10 | AlmaLinux repositories | various free software licenses; see AlmaLinux |
| GNOME Shell and desktop | AlmaLinux AppStream | mostly GPL-2.0-or-later / LGPL |
| Dash to Dock (`gnome-shell-extension-dash-to-dock`) | AlmaLinux AppStream | GPL-2.0-or-later |
| Apps Menu, Places Menu, Background Logo extensions | AlmaLinux AppStream | GPL-2.0-or-later |
| AppIndicator extension (`gnome-shell-extension-appindicator`) | EPEL 10 | GPL-2.0-only |
| `libappindicator-gtk3` | EPEL 10 | LGPL-2 (Callaway) AND LGPL-3.0-only |
| `libindicator-gtk3` | EPEL 10 | GPL-3.0-only |
| `libdbusmenu`, `libdbusmenu-gtk3` | AlmaLinux CRB | (LGPL-3.0-only OR LGPL-2.1-only) AND GPL-3.0-only |
| USBGuard | AlmaLinux AppStream | GPL-2.0-or-later |
| Firefox ESR | AlmaLinux AppStream | MPL-2.0 (package metadata: MPLv1.1 or GPLv2+ or LGPLv2+) |
| uBlock Origin | addons.mozilla.org, installed by Firefox policy | GPL-3.0 |
| Flatpak | AlmaLinux AppStream | LGPL-2.1-or-later |
| Flatpak apps (LibreOffice, GIMP, VLC, Audacity, Bitwarden, Bazaar) | Flathub | each app's own license, shown on Flathub |
| dnf-automatic, OpenSSH, firewalld, chrony, SELinux policy | AlmaLinux | their own licenses |

Licenses for the extensions, libraries, USBGuard, Firefox and Flatpak were read from the AlmaLinux 10.3 / EPEL 10 package metadata
(`rpm -qi`) on 2026-12-17.

`LICENSE` in this repository is the unmodified text of the GNU General Public License version 3.

Trademarks (AlmaLinux, GNOME, Firefox, Bitwarden and others) belong to their owners. District Linux is
not affiliated with or endorsed by any of them.
