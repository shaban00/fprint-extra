# PAM fixtures

`arch/` is a copy of a Manjaro KDE system that has fprint-extra 1.0.0 enabled:

- `etc/`: `/etc/pam.d/{system-auth,system-login,sudo,sddm,polkit-1}` (sudo,
  sddm and polkit-1 contain the unmarked 1.0.0 lines; polkit-1 is the copy
  1.0.0 made of the vendor file)
- `usr/`: `/usr/lib/pam.d/{polkit-1,kde-fingerprint}`
- `state`: `/var/lib/fprint-extra/state` as 1.0.0 left it

Debian and Fedora stacks are not copied: `run.sh` installs the distribution
packages in the container and uses their files.
