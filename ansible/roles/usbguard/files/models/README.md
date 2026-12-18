# Enrolled hardware rules

Put one `50-model-<model>.conf` file here per enrolled computer model. Ansible copies every `*.conf`
in this folder to `/etc/usbguard/rules.d/`. How to make one: `docs/usb-policy.md`, "Enrolling hardware".
