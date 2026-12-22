#!/bin/bash
# Static checks for the District Linux repository. Safe: installs nothing,
# touches no disks. Checks whose tool is missing are reported as SKIPPED.
#   ksvalidator   : python3 -m venv ~/.venvs/ks && ~/.venvs/ks/bin/pip install pykickstart
#   ansible       : pip install ansible-core   (or: sudo dnf install ansible-core)
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
status=0
pass() { echo "PASS    $1"; }
fail() { echo "FAIL    $1"; status=1; }
skip() { echo "SKIPPED $1 ($2 not found)"; }
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

# 1. Kickstart syntax, as Anaconda on AlmaLinux 10 reads it
if command -v ksvalidator >/dev/null; then
    ksvalidator -v RHEL10 kickstart/student.ks >"$tmp/ks.log" 2>&1 \
        && pass "ksvalidator -v RHEL10" || { cat "$tmp/ks.log"; fail "ksvalidator -v RHEL10"; }
else skip "ksvalidator -v RHEL10" ksvalidator; fi

# 2. The %post script and the Flatpak sync script are valid bash
sed -n '/^%post/,/^%end/p' kickstart/student.ks | sed '1d;$d' >"$tmp/post.sh"
bash -n "$tmp/post.sh" && pass "bash -n %post" || fail "bash -n %post"
sed -n "/cat > \/usr\/local\/sbin\/district-flatpak-sync <<'EOF'/,/^EOF\$/p" kickstart/student.ks | sed '1d;$d' >"$tmp/sync.sh"
bash -n "$tmp/sync.sh" && pass "bash -n district-flatpak-sync" || fail "bash -n district-flatpak-sync"

# 2b. One app that can't be installed doesn't stop the others or the updates,
#     and the run still counts as failed. Uses a stand-in "flatpak" command.
mkdir -p "$tmp/bin" "$tmp/etc"
printf '%s\n' '#!/bin/bash' 'echo "$*" >>"$FLATPAK_LOG"' '[[ "$*" != *"flathub org.example.Gone" ]]' >"$tmp/bin/flatpak"
chmod +x "$tmp/bin/flatpak"
printf '%s\n' '# comment' org.example.Gone org.example.Kept >"$tmp/etc/student-apps.txt"
sed "s#/etc/district#$tmp/etc#g" "$tmp/sync.sh" >"$tmp/sync-test.sh"
if ! FLATPAK_LOG="$tmp/flatpak.log" PATH="$tmp/bin:$PATH" bash "$tmp/sync-test.sh" 2>/dev/null \
    && grep -q '^install .*org.example.Kept$' "$tmp/flatpak.log" && grep -q '^update ' "$tmp/flatpak.log"; then
    pass "district-flatpak-sync carries on after one failed app"
else fail "district-flatpak-sync carries on after one failed app"; fi

# 3. Firefox policy is valid JSON
python3 -m json.tool ansible/roles/student_apps/files/policies.json >/dev/null \
    && pass "policies.json is JSON" || fail "policies.json is JSON"

# 4. Kickstart copies == Ansible copies
python3 tests/check_kickstart_copies.py >"$tmp/copies.log" \
    && pass "Kickstart and Ansible copies match" || { cat "$tmp/copies.log"; fail "Kickstart and Ansible copies match"; }

# 5. systemd units written by the Kickstart
if command -v systemd-analyze >/dev/null; then
    for unit in district-flatpak-sync.service district-flatpak-sync.timer; do
        sed -n "/cat > \/etc\/systemd\/system\/$unit <<'EOF'/,/^EOF\$/p" kickstart/student.ks | sed '1d;$d' >"$tmp/$unit"
    done
    cp "$tmp/sync.sh" "$tmp/district-flatpak-sync"; chmod +x "$tmp/district-flatpak-sync"
    sed -i "s#/usr/local/sbin/district-flatpak-sync#$tmp/district-flatpak-sync#" "$tmp/district-flatpak-sync.service"
    systemd-analyze verify "$tmp/district-flatpak-sync.service" "$tmp/district-flatpak-sync.timer" >"$tmp/units.log" 2>&1 \
        && pass "systemd-analyze verify" || { cat "$tmp/units.log"; fail "systemd-analyze verify"; }
else skip "systemd-analyze verify" systemd-analyze; fi

# 6. Ansible playbook syntax
if command -v ansible-playbook >/dev/null; then
    (cd ansible && ANSIBLE_INVENTORY=inventory.example.ini ansible-playbook --syntax-check student.yml >"$tmp/ansible.log" 2>&1) \
        && pass "ansible-playbook --syntax-check" || { cat "$tmp/ansible.log"; fail "ansible-playbook --syntax-check"; }
else skip "ansible-playbook --syntax-check" ansible-playbook; fi

exit $status
