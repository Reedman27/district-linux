# The student desktop

Students get the standard AlmaLinux 10 GNOME 49 desktop with a few changes so it feels familiar to someone
used to Windows or ChromeOS: a dock, a tray, minimise/maximise buttons, an A–Z app grid. Security-relevant
settings are locked; everyday preferences are left alone.

The rule used throughout: **lock a setting only if changing it would weaken the machine's security or
manageability.** Everything else is a default the student can change.

## What changes from stock GNOME

| Change | How | Student can change it? |
|---|---|---|
| Dock always visible at the bottom | Dash to Dock extension | yes: position, size, autohide |
| Tray icons for Bitwarden and other apps | AppIndicator extension | — |
| "Applications" menu with categories (top-left) | Apps Menu extension | — |
| "Places" menu (Home, Documents, …) | Places Menu extension | — |
| Minimise, maximise and close buttons | `button-layout=':minimize,maximize,close'` | yes |
| App grid sorted A–Z | `app-picker-layout` left empty | yes: dragging icons saves a custom order |
| Start on the desktop, not the overview | Dash to Dock `disable-overview-on-startup=true` | yes |
| No drive icons on the dock | Dash to Dock `show-mounts=false` (USB storage is blocked anyway) | yes |
| Favourites on the dock | Firefox, Files, LibreOffice, Bazaar, Bitwarden, Text Editor, Calculator | yes |
| Screen lock after 10 minutes | `idle-delay=600`, `lock-enabled`, `lock-delay=0` | **no** |
| No Alt+F2 run-command box | `disable-command-line=true` | **no** |
| No user administration | `user-administration-disabled=true` | **no** |
| Fixed set of extensions, no installs | `enabled-extensions`, `allow-extension-installation=false`, `disable-user-extensions=false` | **no** |
| GNOME USB protection off | `usb-protection=false` ([why](usb-policy.md#gnomes-usb-protection-is-turned-off)) | **no** |
| No terminal, no GNOME Software | packages not installed (`-ptyxis`, `-gnome-software`) | — |

### How the settings are applied

GNOME reads system defaults from the dconf database `local` (`/etc/dconf/db/local.d/`):

- `00-district-student`: the **locked** settings. Each key is also listed in
  `locks/00-district-student`; a locked key can't be changed by the user, by `gsettings`, or by the
  Settings app.
- `10-district-desktop`: **defaults only**, no locks. A student's own choice overrides them and is stored
  in their home directory.

The Kickstart writes both files; afterwards Ansible (`ansible/roles/student_desktop`) owns them and runs
`dconf update` when they change. The package-owned `/etc/dconf/profile/user` is not modified.

### Why the app grid is A–Z with an empty layout

GNOME stores the app grid's order in `org.gnome.shell app-picker-layout`. AlmaLinux ships a fixed vendor
order there. In GNOME 49's `appDisplay.js`, apps *without* a saved position are sorted with
`a.name.localeCompare(b.name)` and placed after the positioned ones. With an empty layout, no app has a
position, so the whole grid is alphabetical, and newly installed apps fall into place automatically. If a
student drags icons around, GNOME saves their own layout; that's their choice. (Checked by reading the
GNOME 49.5 source extracted from `libshell-17.so`, not yet seen on a screen.)

## Extensions

Only extensions **packaged by AlmaLinux or EPEL** are used, installed as RPMs into
`/usr/share/gnome-shell/extensions/`. None are downloaded from extensions.gnome.org. Updates arrive with
normal system updates and are signed by the repository.

### Chosen

| | Dash to Dock | AppIndicator / KStatusNotifierItem | Apps Menu | Places Menu | Background Logo |
|---|---|---|---|---|---|
| **Purpose** | permanent dock with running apps and favourites | tray icons (StatusNotifierItem) for apps like Bitwarden, Electron and Qt apps | categorized Applications menu, like a Start menu | quick access to Home, Documents, Downloads | AlmaLinux logo on the wallpaper (AlmaLinux default, kept) |
| **Package** | `gnome-shell-extension-dash-to-dock` 102 | `gnome-shell-extension-appindicator` 61 | `gnome-shell-extension-apps-menu` 49.0 | `gnome-shell-extension-places-menu` 49.0 | `gnome-shell-extension-background-logo` |
| **UUID** | `dash-to-dock@micxgx.gmail.com` | `appindicatorsupport@rgcjonas.gmail.com` | `apps-menu@gnome-shell-extensions.gcampax.github.com` | `places-menu@gnome-shell-extensions.gcampax.github.com` | `background-logo@fedorahosted.org` |
| **Source** | AlmaLinux AppStream; upstream micheleg.github.io/dash-to-dock | **EPEL 10** (+ 2 libraries from AlmaLinux CRB); upstream github.com/ubuntu/gnome-shell-extension-appindicator | AlmaLinux AppStream; upstream GNOME `gnome-shell-extensions` | AlmaLinux AppStream; upstream GNOME `gnome-shell-extensions` | AlmaLinux AppStream (part of the Workstation group) |
| **License** | GPL-2.0-or-later | GPL-2.0-only | GPL-2.0-or-later | GPL-2.0-or-later | GPL-2.0-or-later |
| **GNOME versions** (metadata) | 45–49 | 45–49 | 49 | 49 | 49 |
| **Configured by** | dconf defaults (`org.gnome.shell.extensions.dash-to-dock`) | none needed | none | none | none |
| **Updates** | `dnf` / `dnf-automatic` | `dnf` / `dnf-automatic`, from the restricted repo | `dnf` | `dnf` | `dnf` |

Installed by: the Kickstart's `%packages` (AppStream ones) and `%post` (AppIndicator), then kept present by
Ansible.

**Why AppIndicator matters.** GNOME has no tray. Under Wayland, Bitwarden, most Electron apps and Qt apps
show their tray icon through the StatusNotifierItem D-Bus protocol; without an extension that speaks it,
the icon simply doesn't exist, and "minimise to tray" apps can vanish. AppIndicator implements
StatusNotifierWatcher (and also shows legacy XEmbed icons).

**The EPEL decision.** AppIndicator isn't in AlmaLinux's own repositories. Rather than install
`epel-release` (all of EPEL), `/etc/yum.repos.d/district-extras.repo` defines two repositories with
`includepkgs=`, so from them dnf can see exactly five packages and nothing else:

| Repository | Packages visible |
|---|---|
| `district-epel` (EPEL 10, GPG-checked) | `gnome-shell-extension-appindicator`, `libappindicator-gtk3`, `libindicator-gtk3` |
| `district-crb` (AlmaLinux CRB, GPG-checked) | `libdbusmenu`, `libdbusmenu-gtk3` |

The EPEL 10 key fingerprint (`7D8D 15CB FC4E 6268 8591 FB26 33D9 8517 E37E D158`) was checked against
Fedora's published key list. Verified in a container: only those five packages are visible from these
repositories, and the extension installs. `epel-release` isn't installed, so the full EPEL repo never
appears. AlmaLinux 10 already enables its own CRB repository by default (checked in the 10.3 image), so
`district-crb` is a safety net in case CRB is ever turned off; CRB is AlmaLinux's own, signed repository.

**Version pinning.** GNOME and the extensions update together through dnf. An extension that doesn't list
the running GNOME version is disabled by GNOME, not broken. After a minor AlmaLinux release, check on a
test machine that `gnome-extensions list --enabled` still shows all five.

### Evaluated and not used

| Extension / tool | Why not |
|---|---|
| Dash to Panel | a Windows-style taskbar is the other option; a dock was chosen, and running both conflicts |
| Drive Menu | USB storage is blocked, so a removable-drive menu would only confuse |
| Status Icons (`status-icons@…`, AppStream) | only legacy XEmbed icons (Shell.TrayManager); no StatusNotifierItem, so no Bitwarden icon under Wayland |
| Caffeine | its purpose is to stop the screen from locking, which defeats the locked 10-minute lock; EPEL only |
| Clipboard history extensions | keeps copied passwords (from Bitwarden) visible in a menu; not packaged |
| No Overview | needs CRB; Dash to Dock's `disable-overview-on-startup` does the same |
| Window List, Workspace Indicator, Auto Move Windows, etc. (AppStream) | installed with GNOME Workstation but not enabled: not needed for a familiar desktop |
| Anything from extensions.gnome.org | unsigned, unreviewed, per-user; can't be managed or updated centrally |

### GNOME Tweaks and the Extensions app

- **GNOME Tweaks** is not packaged for AlmaLinux 10. Not needed: everything it would set (buttons, fonts,
  startup) is set in dconf above.
- **Extensions app** (`gnome-extensions-app`) isn't installed. Even if a student ran it, it can't install
  (`allow-extension-installation=false`) and can't change which extensions run (`enabled-extensions` and
  `disable-user-extensions` are locked).

## Students can't add extensions: how

Three locked keys:

1. `allow-extension-installation=false`: GNOME won't install from extensions.gnome.org.
2. `enabled-extensions=[…five UUIDs…]`, locked: the list of extensions that run can't be changed.
3. `disable-user-extensions=false`, locked: so a student can't switch all extensions off either.

An extension copied by hand into `~/.local/share/gnome-shell/extensions/` won't run, because it isn't in
the locked `enabled-extensions` list.

## What students can still change

Wallpaper, accent colour, dark mode, fonts and text size, accessibility settings, dock position and size,
favourites, app grid order, keyboard layout, night light, notifications, mouse and touchpad, sound, and
their files in their home directory. Network connections (Wi-Fi) follow GNOME's normal polkit rules.

## Testing

| Level | What | Result |
|---|---|---|
| Automated (container, GNOME Shell 49.5) | as `student`: the 9 security keys report `writable=false`; `button-layout`, `app-picker-layout`, favourites and the Dash to Dock keys are `writable=true` and have the district values | pass |
| Automated | student sets `button-layout` → works; student sets `enabled-extensions` → "The key is not writable" | pass |
| Automated | all enabled extensions installed; each lists GNOME 49 | pass (background-logo comes with the Workstation group, not tested in the minimal container) |
| Automated | `district-extras.repo`: only 5 packages visible; AppIndicator installs | pass |
| VM / physical | how it looks, tray icons, A–Z grid on screen | **not done** |
