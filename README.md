# fprint-extra

[![build](https://github.com/shaban00/fprint-extra/actions/workflows/build.yml/badge.svg)](https://github.com/shaban00/fprint-extra/actions/workflows/build.yml)

Extra drivers for **fprintd** on Linux: fingerprint readers that the stock libfprint doesn't support yet, packaged for Arch, Debian/Ubuntu, Fedora and openSUSE, with a login setup that works out of the box (sudo, polkit, login screen, KDE lock screen) and survives suspend.

## Supported readers

| USB ID | Reader | Status |
|---|---|---|
| `047d:8227` | Kensington VeriMark IT 2.0 (USB-C) | Tested: Manjaro, KDE Plasma 6 |
| `047d:8228` | Kensington VeriMark Desktop 2.0 (K64741WW) | Supported by the upstream driver work, not tested here |

Check yours with `lsusb | grep 047d`. Other Kensington readers (`047d:00f2`, `047d:8054`, …) use different chips and are **not** supported.

Once installed you get fingerprint login for:

- `sudo` (finger first; wait or press Ctrl+C for the password prompt)
- polkit prompts (KDE/GNOME admin dialogs, `pkexec`)
- the SDDM or LightDM login screen (leave the password empty, press Enter, touch the reader)
- the KDE Plasma 6 lock screen and GNOME/GDM (they use their own built-in fingerprint services)
- KDE System Settings → Users → *Configure Fingerprint Authentication*

Your password keeps working everywhere.

## Install

Copy and paste the command for your distribution. It downloads the latest release and installs it.

**Arch / Manjaro / EndeavourOS / CachyOS**

```bash
curl -fLo /tmp/fprint-extra.pkg.tar.zst https://github.com/shaban00/fprint-extra/releases/latest/download/fprint-extra-x86_64.pkg.tar.zst && sudo pacman -U /tmp/fprint-extra.pkg.tar.zst
```

**Debian 12+ / Ubuntu 22.04+ / Linux Mint / Pop!_OS**

```bash
curl -fLo /tmp/fprint-extra.deb https://github.com/shaban00/fprint-extra/releases/latest/download/fprint-extra-amd64.deb && sudo apt install /tmp/fprint-extra.deb
```

**Fedora / Nobara**

```bash
sudo dnf install https://github.com/shaban00/fprint-extra/releases/latest/download/fprint-extra-fedora-x86_64.rpm
```

**openSUSE Tumbleweed**

```bash
sudo zypper install --allow-unsigned-rpm https://github.com/shaban00/fprint-extra/releases/latest/download/fprint-extra-opensuse-x86_64.rpm
```

The package pulls in `fprintd` and its PAM module, installs the driver, and turns on fingerprint login. Then enroll a finger in your desktop's user settings, or:

```bash
fprintd-enroll -f right-thumb $USER
```

Shift the finger slightly on every press: the sensor is small and better coverage means fewer failed reads. Check everything with:

```bash
fprint-extra status
```

To update, run the install command again.

## Uninstall

| Distribution | Command |
|---|---|
| Arch / Manjaro | `sudo pacman -R fprint-extra` |
| Debian / Ubuntu | `sudo apt remove fprint-extra` |
| Fedora | `sudo dnf remove fprint-extra` |
| openSUSE | `sudo zypper remove fprint-extra` |

Removing the package undoes all login changes and restores your distribution's defaults.

## Commands

    fprint-extra status          # reader, driver and login configuration
    sudo fprint-extra disable    # password-only login, driver stays installed
    sudo fprint-extra enable     # turn fingerprint login back on

## How it works

- **Driver.** A full libfprint (all default drivers, so other readers keep working) with the Kensington IDs in its `realtek` driver, installed to `/opt/fprint-extra/lib`. It does not replace your distribution's libfprint: a systemd drop-in (`/usr/lib/systemd/system/fprintd.service.d/fprint-extra.conf`) makes only fprintd load it, so distribution updates don't overwrite it.
- **Login.** Fingerprint is added to the PAM files of `sudo`, `polkit-1` and `sddm`/`lightdm`, and taken out of the shared stacks (`system-auth`, `common-auth`). On the login screen a typed password is checked first, so password logins are instant and KWallet/GNOME Keyring still unlock.

Every PAM file is backed up to `/var/lib/fprint-extra/backups/` before it is changed.

## Troubleshooting

- **"No devices available"**: unplug and replug the reader, then `fprint-extra status`. Plug it straight into the computer if it's on an unpowered hub.
- **Stuck / "Device was already claimed"**: `sudo systemctl kill -s KILL fprintd` (it restarts on demand).
- **Finger often not recognised**: re-enroll it with more varied placement (KDE: the ↺ button next to the finger).
- **Rolling distributions (Arch, Tumbleweed)**: if a big library update ever breaks the driver, install the newest release, or build it yourself (below).
- **Logs**: `journalctl -b | grep -i -E "fprint|kensington"`

## Build from source

    git clone https://github.com/shaban00/fprint-extra.git
    cd fprint-extra
    packaging/build.sh arch       # or debian, fedora, opensuse  (add --deps as root to install build deps)

The package is written to `dist/`. Releases are built the same way by GitHub Actions (`.github/workflows/build.yml`) inside each distribution's container. Pushing a tag `vX.Y.Z` publishes a release.

## Credits and license

- [libfprint](https://gitlab.freedesktop.org/libfprint/libfprint), LGPL-2.1-or-later.
- The realtek driver work for the Kensington VeriMark Desktop 2.0 (047d:8228) is by Justin Edmund ([jedmund/verimark-kit](https://github.com/jedmund/verimark-kit)), reverse-engineered from the Windows driver. This project vendors that libfprint tree (see [`libfprint/VENDORED.md`](libfprint/VENDORED.md)), adds the 047d:8227 ID, and provides its own packaging and login setup.