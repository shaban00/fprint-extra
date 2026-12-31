# fprint-extra

[![build](https://github.com/shaban00/fprint-extra/actions/workflows/build.yml/badge.svg)](https://github.com/shaban00/fprint-extra/actions/workflows/build.yml)

Extra drivers for **fprintd** on Linux: fingerprint readers that the stock libfprint doesn't support yet, packaged for Arch, Debian/Ubuntu, Fedora and openSUSE, with a login setup that works out of the box (sudo, polkit, login screen, KDE lock screen) and survives suspend.

## Supported readers

| USB ID | Reader | Status |
|---|---|---|
| `047d:8227` | Kensington VeriMark IT 2.0 (USB-C) | Tested: Manjaro, KDE Plasma 6 |
| `047d:8228` | Kensington VeriMark Desktop 2.0 (K64741WW) | Supported by the upstream driver work, not tested here |

Check yours with `lsusb | grep 047d`. Other Kensington readers (`047d:00f2`, `047d:8054`, …) use different chips and are **not** supported.

After `sudo fprint-extra enable` you get fingerprint login for:

- `sudo` (finger first; wait or press Ctrl+C for the password prompt)
- polkit prompts (KDE/GNOME admin dialogs, `pkexec`)
- the SDDM or LightDM login screen (leave the password empty, press Enter, touch the reader)
- the KDE Plasma 6 lock screen and GNOME/GDM (they use their own built-in fingerprint services)
- KDE System Settings → Users → *Configure Fingerprint Authentication*

Your password keeps working everywhere. Before relying on a fingerprint for `sudo`, read the [Security model](#security-model): `sudo fprint-extra enable --lockscreen-only` limits it to the lock screen.

## Install

Copy and paste the command for your distribution. It downloads the latest release into a new private temporary folder and installs it.

**Arch / Manjaro / EndeavourOS / CachyOS**

```bash
d=$(mktemp -d) && curl -fLo "$d/fprint-extra.pkg.tar.zst" https://github.com/shaban00/fprint-extra/releases/latest/download/fprint-extra-x86_64.pkg.tar.zst && sudo pacman -U "$d/fprint-extra.pkg.tar.zst"
```

**Debian 12+ / Ubuntu 22.04+ / Linux Mint / Pop!_OS**

```bash
d=$(mktemp -d) && curl -fLo "$d/fprint-extra.deb" https://github.com/shaban00/fprint-extra/releases/latest/download/fprint-extra-amd64.deb && sudo apt install "$d/fprint-extra.deb"
```

**Fedora / Nobara**

```bash
sudo dnf install https://github.com/shaban00/fprint-extra/releases/latest/download/fprint-extra-fedora-x86_64.rpm
```

**openSUSE Tumbleweed**

```bash
sudo zypper install --allow-unsigned-rpm https://github.com/shaban00/fprint-extra/releases/latest/download/fprint-extra-opensuse-x86_64.rpm
```

The package pulls in `fprintd` and its PAM module and installs the driver. Fingerprint login stays off until you choose where to use it (read the [Security model](#security-model) first):

```bash
sudo fprint-extra enable                    # sudo, polkit, login screen and lock screen
sudo fprint-extra enable --lockscreen-only  # lock screen only; password for sudo, polkit, login
```

Updating keeps whatever you chose. Then enroll a finger in your desktop's user settings, or:

```bash
fprintd-enroll -f right-thumb $USER
```

Shift the finger slightly on every press: the sensor is small and better coverage means fewer failed reads. Check everything with:

```bash
fprint-extra status
```

To update, run the install command again. To check that a download really comes from this repository, see [Verify a download](#verify-a-download).

## Verify a download

Release files published after 1.0.0 carry a signed build provenance attestation: proof that GitHub Actions built the file from a tagged commit of this repository with `.github/workflows/build.yml`, and that nobody uploaded or swapped it by hand. With the [GitHub CLI](https://cli.github.com/) (`gh auth login` once):

```bash
d=$(mktemp -d) && cd "$d"
curl -fLO https://github.com/shaban00/fprint-extra/releases/latest/download/fprint-extra-x86_64.pkg.tar.zst
gh attestation verify fprint-extra-x86_64.pkg.tar.zst --repo shaban00/fprint-extra \
    --signer-workflow shaban00/fprint-extra/.github/workflows/build.yml
sudo pacman -U ./fprint-extra-x86_64.pkg.tar.zst
```

Use the file name for your distribution (`fprint-extra-amd64.deb`, `fprint-extra-fedora-x86_64.rpm`, `fprint-extra-opensuse-x86_64.rpm`) and its install command. Install only if `gh` prints `Verification succeeded`. `SHA256SUMS` only detects a damaged download; it comes from the same place as the files, so it can't show they are genuine. The packages are not GPG-signed, which is why openSUSE needs `--allow-unsigned-rpm`.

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
    sudo fprint-extra enable --lockscreen-only   # only the KDE lock screen / GNOME; password for sudo, polkit, login

## How it works

- **Driver.** A full libfprint (upstream's default drivers, so other readers keep working) with the Kensington IDs in its `realtek` driver, installed to `/opt/fprint-extra/lib`. It does not replace your distribution's libfprint: a systemd drop-in (`/usr/lib/systemd/system/fprintd.service.d/fprint-extra.conf`) makes only fprintd load it, so distribution updates don't overwrite it.
- **Updates.** While fprint-extra is installed, fprintd (which runs as root) uses this copy of libfprint for **every** reader, not your distribution's. Security fixes to your distribution's libfprint reach fprintd only with a new fprint-extra release; remove the package if you'd rather depend on your distribution alone.
- **Login.** Fingerprint is added to the PAM files of `sudo`, `polkit-1` and `sddm`/`lightdm`, and taken out of the shared stacks (`system-auth`, `common-auth`). On the login screen a typed password is checked first, so password logins are instant and KWallet/GNOME Keyring still unlock.
- **Lockouts still apply.** In front of the fingerprint line, `enable` repeats the checks your distribution's shared stack runs before accepting anyone (`pam_faillock preauth`, `pam_shells`, `pam_nologin`, copied with their options), the same order KDE uses for its lock screen. A finger can't get into an account that faillock has locked, that has a `nologin` shell, or while `/etc/nologin` exists, and failed fingerprint prompts count toward the faillock limit.
- **Marked lines.** Everything `enable` adds sits between `# fprint-extra: begin` and `# fprint-extra: end`; `disable` and package removal take out exactly that block, so the file is restored byte for byte.

Every PAM file is backed up to `/var/lib/fprint-extra/backups/` before it is changed.

## Security model

Read this before you let a fingerprint replace your password for `sudo`.

- **The computer can't check the reader.** The VeriMark compares the finger on the device and answers "match, slot N" in plain USB messages: there's no encryption and no proof that the answer comes from a genuine reader. A programmable USB gadget that pretends to be a `047d:8227` and always answers "match" would pass every fingerprint check. With the full setup that means `sudo` and polkit (root) and the login screen, for anyone who gets a minute alone with the unlocked or locked machine.
- **A print isn't tied to you or to this computer.** The computer only remembers which slot on the reader holds your finger. Anyone who can enroll their own finger into that slot, for example by taking the reader to another computer or to Windows, is then accepted as you. Treat the reader like a key: whoever holds it can change whose finger it accepts.
- **Lockouts still apply.** A finger can't get into an account that faillock has locked, that has a `nologin` shell, or while `/etc/nologin` exists (see *How it works*). Where your distribution uses faillock (Arch/Manjaro, Fedora), a fingerprint prompt that ends with only non-matching fingers (3 touches by default) counts as one failed login, like a wrong password; a timeout, Ctrl+C or an accepted finger doesn't, and an accepted finger resets the count. Distributions without faillock (Debian/Ubuntu by default) put no limit on fingerprint prompts, and neither do KDE's and GNOME's own lock-screen fingerprint services.
- **Your password always works**, everywhere a fingerprint does.

These limits come from the reader's protocol; no software change on the computer can remove them. Choose how much a fingerprint may unlock:

| Command | Fingerprint is used for | Password only |
|---|---|---|
| `sudo fprint-extra enable` | sudo, polkit, SDDM/LightDM login, KDE lock screen, GNOME | — |
| `sudo fprint-extra enable --lockscreen-only` | KDE lock screen; GNOME login and lock screen (GNOME uses one service for both) | sudo, polkit, SDDM/LightDM login |
| `sudo fprint-extra disable` | KDE lock screen and GNOME still offer it while fingers are enrolled | everything fprint-extra had set up |

If the laptop is ever out of your sight where someone could plug something in, use `--lockscreen-only`. On Fedora, GNOME's fingerprint login and lock screen go through authselect's `with-fingerprint` feature, which `enable` turns off (it would add the fingerprint to `sudo` behind your back), so there GNOME falls back to the password in both modes. To stop fingerprint use completely, also delete the enrolled prints: `fprintd-delete $USER`.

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