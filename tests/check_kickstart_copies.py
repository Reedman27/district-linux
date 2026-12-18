#!/usr/bin/env python3
"""Check that files the Kickstart writes are identical to the Ansible copies.

The Kickstart embeds some configuration files as here-documents
(cat > PATH <<'EOF' ... EOF) so a new machine is configured before Ansible
first runs. Ansible owns those files afterwards. This script fails if the two
copies differ, so a change made in one place is not forgotten in the other.
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
KICKSTART = ROOT / "kickstart" / "student.ks"
ROLES = ROOT / "ansible" / "roles"

# installed path -> file in an Ansible role
PAIRS = {
    "/etc/usbguard/rules.d/10-district-base.conf": "usbguard/files/10-district-base.conf",
    "/etc/dconf/db/local.d/00-district-student": "student_desktop/files/dconf/00-district-student",
    "/etc/dconf/db/local.d/locks/00-district-student": "student_desktop/files/dconf/locks/00-district-student",
    "/etc/dconf/db/local.d/10-district-desktop": "student_desktop/files/dconf/10-district-desktop",
    "/etc/yum.repos.d/district-extras.repo": "student_desktop/files/district-extras.repo",
    "/etc/firefox/policies/policies.json": "student_apps/files/policies.json",
    "/etc/district/student-apps.txt": "student_apps/files/student-apps.txt",
}


def heredoc(text, path):
    match = re.search(r"cat > " + re.escape(path) + r" <<'EOF'\n(.*?\n)EOF\n", text, re.S)
    return match.group(1) if match else None


def main():
    text = KICKSTART.read_text()
    failed = False
    for path, role_file in PAIRS.items():
        ks_copy = heredoc(text, path)
        role_copy = (ROLES / role_file).read_text()
        if ks_copy is None:
            print(f"MISSING  {path} is not written by the Kickstart")
            failed = True
        elif ks_copy != role_copy:
            print(f"DIFFERS  {path} != ansible/roles/{role_file}")
            failed = True
        else:
            print(f"same     {path}")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
