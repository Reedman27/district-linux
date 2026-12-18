# Contributing to District Linux

Thanks for your interest! Bug reports, corrections, test results from real hardware, documentation fixes
and code are all welcome. District Linux is maintained by Reedman27 in spare time, so replies may take a
while.

## Reporting bugs and asking for features

The GitHub copy is a read-only push mirror; use Forgejo for issues and pull requests.

Open an issue on the [repository](https://serverhat.tail973a97.ts.net:8443/Reedman27/district-linux/issues).
Helpful reports say:

- the AlmaLinux version (`cat /etc/almalinux-release`) and the District Linux commit you installed from,
- the computer model, if hardware is involved,
- what you did, what you expected, and what happened,
- relevant logs: `/root/ks-post.log`, `journalctl -u usbguard`, `journalctl -u district-flatpak-sync`,
  `sudo ausearch -m avc -ts today -i` for SELinux.

**Never paste** password hashes, private SSH keys, a filled-in Kickstart, your `inventory.ini`, or real
student names, usernames or hostnames. Redact anything you don't want public.

Security problems go through [SECURITY.md](SECURITY.md), not a public issue.

## Making a change

1. **Never run `student.ks` on a machine with data you need.** It erases every disk. Use a VM.
2. Change the file in the place it lives:
   - configuration files are in `ansible/roles/*/files/`;
   - if the Kickstart writes the same file (see `tests/check_kickstart_copies.py`), make the identical
     change in `kickstart/student.ks`.
3. Comment what the setting does and why, in plain language.
4. Run the checks:

   ```bash
   tests/validate.sh
   ```

   It needs `ksvalidator` (pip `pykickstart`) and `ansible-playbook` (pip `ansible-core`) for full
   coverage; missing tools are reported as SKIPPED, not passed.
5. Say in the pull request how you tested it, using the levels from the README: syntax, automated
   (container), VM, or physical. "Not tested on hardware" is a fine answer; an unstated one isn't.
6. Update the docs that describe what you changed.

## What fits

- Fixes, and things that make the student workstation more reliable or easier to understand.
- Enrolled hardware rules for computer models (`ansible/roles/usbguard/files/models/`), with the model name
  and how you reviewed them.
- Test results from VMs and real hardware.

Changes that add a new repository, a large dependency, or loosen a security boundary need a reason tied to
the [philosophy](docs/philosophy.md). Open an issue to discuss them first.

## License

By contributing, you agree that your contribution is licensed under GPL-3.0-or-later, the project's
license.
