# District Linux

Kickstart installs for the District Linux Initiative: AlmaLinux 10 (x86-64-v3) school workstations.

| Role | File | Status |
|---|---|---|
| Student | `kickstart/student.ks` | audited 2026-12-17; validated and container-tested; **not yet installed in a VM** |
| Teacher | — | later |
| IT | — | later |

Docs:

- [docs/student-kickstart.md](docs/student-kickstart.md): what the student Kickstart does and why, security
  boundaries, Firefox, Flatpak, SELinux, how to test, open decisions.
- [docs/audit-2026-12-17.md](docs/audit-2026-12-17.md): the audit, its findings and their status.

## Before the first install

`student.ks` **erases every disk** in the machine. Use a VM first.

Replace the four `REPLACE_ME` values in a local copy:

```bash
openssl passwd -6           # itadmin's sudo password, then student's
grub2-mkpasswd-pbkdf2       # GRUB password hash
cat ~/.ssh/id_ed25519.pub   # the IT machine's public key, for sshkey
```

## Validate

```bash
python3 -m venv ~/.venvs/ks && ~/.venvs/ks/bin/pip install pykickstart
~/.venvs/ks/bin/ksvalidator -v RHEL10 kickstart/student.ks
```

## Install

1. Download the AlmaLinux 10 x86_64 **DVD** ISO.
2. Either serve the file (`python3 -m http.server 8000` in `kickstart/`) and add
   `inst.ks=http://YOUR-IP:8000/student.ks` to the installer's boot line,
3. or bake it in: `mkksiso --ks kickstart/student.ks AlmaLinux-10-x86_64-dvd.iso District-Student.iso`
   (`sudo dnf install lorax`).

About 5 minutes after the first boot, `district-flatpak-sync.timer` installs the approved Flatpaks.
Check with `ssh itadmin@HOST 'systemctl list-timers; flatpak list --system --app'`.
Install log: `/root/ks-post.log`. Firefox policy: open `about:policies`.
The full post-install checklist is in [docs/student-kickstart.md](docs/student-kickstart.md#validating-and-testing-safely).
