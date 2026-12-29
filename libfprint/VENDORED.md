# Vendored libfprint tree

This directory is a complete copy of libfprint (LGPL-2.1-or-later, see
`COPYING`) with a working `realtek` driver for the Kensington VeriMark
readers. It is the only code this project builds.

## Where it comes from

- Upstream: libfprint master snapshot, version 1.94.100
  (https://gitlab.freedesktop.org/libfprint/libfprint)
- The realtek driver changes for the Kensington VeriMark Desktop 2.0
  (047d:8228) were written by Justin Edmund and published in
  `jedmund/verimark-kit` (https://github.com/jedmund/verimark-kit),
  commit `4873913e21cbcb10b12e4900d0cefdd9ab005e4c` (2026-10-17).
  Protocol notes: `docs/FINDINGS.md` in that repository.
- This project's changes on top of that commit:
  - `libfprint/drivers/realtek/realtek.c`: added USB ID `047d:8227`
    (Kensington VeriMark IT 2.0 USB-C).

## Differences from a full upstream checkout (inherited from verimark-kit)

- `tests/`, `examples/`, `doc/`, `demo/` are not included. `meson.build`
  guards `subdir('tests')` and `subdir('examples')` behind boolean options
  (`-Dtests=false -Dexamples=false`).
- `tests/fpi-test-emulation.h` (normally generated) is a static placeholder.

## Building

    meson setup builddir -Dtests=false -Dexamples=false -Ddoc=false \
        -Dintrospection=false -Dudev_rules=disabled -Dudev_hwdb=disabled
    meson compile -C builddir

Result: `builddir/libfprint/libfprint-2.so.2.0.0`. The repository's
`scripts/build-lib.sh` does exactly this.

## Do not re-introduce (from the verimark-kit notes)

- Never send `05 11` (update_template) to this firmware: it triggers a flash
  operation and firmware reboot and erases the stored fingerprints.
- The saved print must byte-match the device record, or fprintd silently
  deletes it ("unknown to device").
