# Redmi Pad SE: Arch Linux ARM + i3 session

Lowest-overhead Linux session for the rooted Redmi Pad SE (`xun`, Snapdragon 680,
Adreno 610, 8 GB RAM, Android 15, Magisk 31.1). Android stays the host OS. Linux
runs in a chroot at `/data/linux`, and its display is Termux:X11 running `i3` and
`polybar`. You switch into it with the **Linux** home-screen button, and back to
Android by leaving Termux:X11.

Status: in daily use on the tablet.

## Layout

```text
tablet/
├── README.md
├── device.env                 settings shared by every script (paths, user, uid, timezone)
├── config/                    tablet-only configs
│   ├── i3/config              Alt binds, same layout as ../i3/config; title bars and gaps for touch
│   ├── polybar/config.ini     single top bar with fullscreen / close buttons
│   ├── polybar/launch.sh
│   ├── fish/conf.d/ssh-agent.fish   XDG_RUNTIME_DIR + shared ssh-agent (no systemd)
│   ├── ssh/sshd_config.d/10-tablet.conf
│   └── Xresources             urxvt colours and font
├── device/
│   └── chroot.sh              Android-side helper (root): mount, umount, shell, run,
│                              session, running, restart-services
├── chroot/                    runs INSIDE the chroot
│   ├── packages.list
│   ├── setup-base.sh          root: kernel removal, pacman, packages, locale, user, sudo
│   ├── install-configs.sh     root: links synced configs, sshd config, authorized_keys
│   ├── import-ssh.sh          root: merges keys staged by host/push-ssh-keys.sh
│   ├── install-yay.sh         user: fakeroot-tcp + yay from the AUR
│   ├── install-cursor.sh      root: Cursor editor from the official arm64 AppImage
│   └── start-i3.sh            installed as /usr/local/bin/tablet-i3
├── host/                      runs on the PC over adb
│   ├── lib.sh                 root_sh / root_stdin / push_helper
│   ├── bootstrap-chroot.sh    extracts the rootfs, installs the helper
│   ├── sync-configs.sh        pushes configs, helper, and Termux files
│   └── push-ssh-keys.sh       copies chosen ~/.ssh keys into the chroot user's ~/.ssh
├── termux/                    installed into Termux by sync-configs.sh
│   ├── start-linux.sh         -> ~/bin
│   ├── stop-linux.sh          -> ~/bin
│   ├── termux.properties      -> ~/.termux (one-row extra-keys bar)
│   └── shortcuts/tasks/       -> ~/.shortcuts/tasks (Termux:Widget buttons)
└── local/                     gitignored: work-specific scripts, never committed
```

Shared configs (`fish/config.fish`, `vim/`, `git/gitconfig`) are not duplicated;
`host/sync-configs.sh` copies them from the repo root. `authorized_keys` is generated
at sync time from `~/.ssh/id_ed25519.pub` (override with `AUTHORIZED_KEY=...`), so no
key material is stored in the repo.

On the tablet:

| Path | What |
|------|------|
| `/data/linux` | Arch rootfs |
| `/data/linux/opt/dotfiles-tablet` | synced configs (`/opt/dotfiles-tablet` inside the chroot) |
| `/data/local/tablet-linux` | root-only helper: `chroot.sh`, `device.env`, Termux files |
| Termux `$PREFIX/var/run/x11` | Termux:X11 `TMPDIR`: socket, lock, server log |
| Termux `~/bin`, `~/.shortcuts`, `~/.termux` | launch scripts, widget buttons, key bar |

## How it works

- **Mounts** are done by `device/chroot.sh` through `su -t 0`, Magisk's global mount
  namespace, so adb and Termux see the same mounts.
- **`/data` is `nosuid,nodev`**, so the helper bind-mounts `/data/linux` onto itself
  and remounts it `suid,dev`. Without this, `sudo` cannot work.
- **The chroot user has the Termux app uid** (`USER_UID` in `device.env`), so it can
  open the Termux:X11 socket and gets Android's network permission.
- **Display socket:** `start-linux.sh` runs `termux-x11` with
  `TMPDIR=$PREFIX/var/run/x11`. Only `.X11-unix` from there is bind-mounted into the
  chroot; the chroot's `/tmp` is its own tmpfs. Termux's own `$PREFIX/tmp` is not
  used because Termux empties it when it starts fresh (e.g. from the widget), which
  deletes a live socket.
- **pacman's systemd-tmpfiles hook** is disabled for `/tmp` (`/etc/tmpfiles.d/`
  masks in `setup-base.sh`); it would chown shared dirs to root.
- **Activity start:** Android 15 blocks background tasks (the widget) from opening
  Termux:X11, even with `SYSTEM_ALERT_WINDOW`, so `start-linux.sh` runs `am start` as root.
- **Services:** the helper starts `sshd` and `tailscaled` on every mount, and creates
  `/run/user/<uid>` (there is no systemd or logind).
- **OpenVPN in the chroot:** Android's policy routing sends all traffic to the Wi-Fi
  table, so routes OpenVPN adds are ignored. The helper adds `ip rule ... lookup main`
  for each network in `VPN_ROUTE_NETS` (`device.env`) on every mount.
- **Remote commands** from the PC go through `root_sh`, which quotes the whole line
  for the tablet's shell. A plain `adb shell su -c "a && b"` runs `b` as the
  unprivileged shell user. `root_stdin` streams data (e.g. a tar) to a root command.
- **Process lookups** in the helper use one `ls -l /proc/*/root`; a readlink per
  process takes about a minute on Android.

## Procedure

### 1. One-time Android setup (on the tablet)

1. Open **Termux** once so it installs its base system, then run:
   `pkg update && pkg install x11-repo && pkg install termux-x11-nightly`
2. **Battery:** set Termux and Termux:X11 to *No restrictions*, and lock both in
   Recents. HyperOS kills background apps otherwise.
3. **Developer options:** turn on *Disable child process restrictions*, if present.
4. **Termux:X11 preferences:** enable capturing system shortcuts so Alt
   combinations reach i3. Set the display resolution to a custom landscape size,
   around 1600x1000. Turn on *Reseed screen while soft keyboard is open*, so the
   screen shrinks above the keyboard instead of sliding the bar out of view. Set
   *Extra keys config* to
   `[['ESC','CTRL','ALT','UP','DOWN','KEYBOARD']]`
   for a single-row key bar. Termux:X11 keeps this separately from Termux's
   `termux.properties`.
5. **Superuser:** grant Termux and Termux:X11 root in Magisk. Termux scripts call
   plain `su`; Magisk's binary is at `/debug_ramdisk/su` inside apps, not
   `/system/bin/su`.
6. **Home-screen button:** install the **GitHub** build of Termux:Widget. It
   must match Termux's signing key.
   ```bash
   adb install termux-widget-app_v0.15.0+github.debug.apk
   adb shell appops set com.termux SYSTEM_ALERT_WINDOW allow
   ```
   `sync-configs.sh` installs the **Linux** and **Linux stop** buttons into
   `~/.shortcuts/tasks`. Add them from the home screen's Widgets list under
   Termux:Widget.
7. **Keyboard (optional):** Gboard → Preferences → Keyboard height → Short, and turn
   off voice typing to slim its toolbar. Swipe down in Termux:X11 to toggle its key bar.
8. **Physical keyboard (USB dock):** the dock needs its own power input, or the tablet
   stays a USB device and sees no keyboard. In Termux:X11 preferences turn off
   *Show IME while external keyboard connected*. If keys double, enable Android's
   Bounce keys; HyperOS hides the menu, so set it directly:
   `settings put secure accessibility_bounce_keys 50` (milliseconds; 0 turns it off).

While the dock uses the USB port there is no adb, but root on the Linux side can
run Android commands over SSH: `sudo chroot /proc/1/root /system/bin/sh -c "PATH=/system/bin; <cmd>"`.

### 2. Rootfs and base system (from the PC)

Download `ArchLinuxARM-aarch64-latest.tar.gz` and push it to `/data/local/tmp/`.

```bash
cd ~/git/Github/dotfiles
tablet/host/bootstrap-chroot.sh   # extract to /data/linux, install helper
tablet/host/sync-configs.sh       # configs, helper, Termux files
adb shell "su -t 0 -c '/data/local/tablet-linux/chroot.sh run /opt/dotfiles-tablet/tablet/chroot/setup-base.sh'"
tablet/host/sync-configs.sh       # again: user now exists, so configs and sshd get set up
```

Then set your password (used for SSH password logins) in a root shell in the chroot:

```bash
adb shell -t "su -t 0 -c '/data/local/tablet-linux/chroot.sh shell'"
passwd alxhoff
```

The user has passwordless `sudo` (`/etc/sudoers.d/10-nopasswd`).

### 3. Optional extras

```bash
# SSH on port 22 starts at the next mount; or restart it now:
adb shell "su -t 0 -c '/data/local/tablet-linux/chroot.sh restart-services'"
ssh alxhoff@<tablet-ip>

# yay (AUR); run as the user, e.g. over SSH
ssh alxhoff@<tablet-ip> bash /opt/dotfiles-tablet/tablet/chroot/install-yay.sh

# Cursor editor (Alt+i in i3); re-run to update
adb shell "su -t 0 -c '/data/local/tablet-linux/chroot.sh run /opt/dotfiles-tablet/tablet/chroot/install-cursor.sh'"

# Tailscale: log in once on the tablet
sudo tailscale up

# Copy SSH keys from the PC (streamed over adb, never stored in the repo)
tablet/host/push-ssh-keys.sh -H github.com id_ed25519
```

Tailscale runs in userspace mode: tailnet peers can reach the tablet (e.g. SSH), but
programs in the chroot reach other tailnet hosts only through a proxy. The Android
Tailscale app gives the whole device full access instead.

Work-specific setup scripts go in `tablet/local/` (gitignored) and can use
`host/lib.sh` and `host/push-ssh-keys.sh`.

### 4. Use it

Tap **Linux** on the home screen (or run `~/bin/start-linux.sh` in Termux). It
starts the display if needed, brings Termux:X11 to the front, and starts i3; tapping
it again only brings the desktop forward. **Linux stop** (`~/bin/stop-linux.sh`)
stops everything in the chroot, unmounts it, and closes Termux:X11. While the
desktop runs, Termux's notification shows "1 task"; that is the start script.

On first start, run `vim +PlugInstall +qall` in a terminal so coc and the other
plugins finish setting up on ARM.

In i3, polybar's top-right buttons toggle fullscreen and close the focused window;
long-pressing a title bar also closes it.

After changing anything under `tablet/` or the shared configs, re-run
`tablet/host/sync-configs.sh`.

## If something fails

- **pacman downloads fail with a sandbox or landlock error:** `setup-base.sh` sets
  `DisableSandbox` and comments out `DownloadUser`; the kernel has no Landlock.
- **makepkg fails in fakeroot:** the kernel has no SysV IPC; `install-yay.sh`
  replaces `fakeroot` with `fakeroot-tcp`.
- **Black screen:** check that `$PREFIX/var/run/x11/.X11-unix/X0` exists, that
  `/proc/net/unix` lists it without a leading `@`, and that it is visible as
  `/tmp/.X11-unix/X0` in the chroot. Check that `USER_UID` in `device.env` still
  matches Termux's appId. **Linux stop** then **Linux** restarts everything.
- **Nothing opens after tapping Linux:** the start may still be running; Termux's
  notification shows it as a task. Bring it forward with
  `su -t 0 -c "am start --user 0 -n com.termux.x11/.MainActivity"`.
- **No network inside the chroot as the user:** confirm `id` shows the `inet`
  group and the Termux uid.
- **SSH host key warning on the PC:** the tablet's DHCP address may have belonged to
  another device. Compare the fingerprint over adb
  (`/data/linux/etc/ssh/ssh_host_ed25519_key.pub`), then `ssh-keygen -R <ip>`.
- **Termux reinstalled:** its uid changes. Update `USER_UID` in `device.env`, then
  in the chroot run `usermod -u <new> alxhoff && groupmod -g <new> alxhoff`, and re-sync.

## Not in this setup

- Audio and GPU acceleration (X is software-rendered; Electron apps get `--disable-gpu`).
- Containers (Docker, flatpak, distrobox): the Android kernel lacks the namespaces.
- ML4W, Hyprland, and PC-only display or Steam scripts.
- The default `alarm` account (password `alarm`) and root password `root` from the
  Arch ARM image still exist; SSH only allows `alxhoff`.
