# services/

Reserved for independently managed systemd units:

- `user/`   → `~/.config/systemd/user/`
- `system/` → `/etc/systemd/system/`

**`install.sh` does not deploy, enable, or start anything here.** Each service is
an explicit opt-in. See [the services design note](../docs/DESIGN.md#services)
for the requirements that apply before a unit is added.

## Proton Mail Bridge (Arch)

Sign in once in the GUI and allow keyring access. From the repo root:

```sh
bash services/user/protonmail-bridge.sh --dry-run
bash services/user/protonmail-bridge.sh --enable
```

This links Arch's `protonmail-bridge.service` (noninteractive core) to the
user's graphical session and moves the GUI login entry to the printed backup
folder. No credentials are stored in the dots. Leave GUI autostart off.
The current instance is untouched. After logging out and back in, check:

```sh
systemctl --user status protonmail-bridge.service
ss -ltnp | grep '"bridge"'  # IMAP/SMTP should listen only on loopback
```

To manage accounts, stop the service before opening the GUI. Quit the GUI
fully before starting the service again. To undo, run `systemctl --user
disable --now protonmail-bridge.service` and restore the backed-up desktop
file to `~/.config/autostart/` or enable autostart in the GUI.
