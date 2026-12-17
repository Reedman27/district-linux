# District Linux

Kickstart installs for the District Linux Initiative: AlmaLinux 10 (x86-64-v3) school workstations.

| Role | File | Status |
|---|---|---|
| Student | `kickstart/student.ks` | written, validated, not yet test-installed |
| Teacher | — | later |
| IT | — | later |

## Before the first install

`student.ks` **erases every disk** in the machine. Use a VM first.

Replace the three `REPLACE_ME` values:

```bash
openssl passwd -6        # run twice: one hash for itadmin, one for student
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

After the first boot, give it a few minutes online: `district-apps.service` installs the Flatpaks.
Check with `ssh itadmin@HOST 'systemctl status district-apps; flatpak list'`.
Install log: `/root/ks-post.log`. Firefox policy: open `about:policies`.
