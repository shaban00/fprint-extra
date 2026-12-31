# Built from a prebuilt staging tree: rpmbuild --define "stage /path" ...
Name:           fprint-extra
Version:        %{kf_version}
Release:        %{kf_release}
Summary:        Extra fprintd drivers (Kensington VeriMark) and fingerprint login setup
License:        LGPL-2.1-or-later
URL:            %{kf_homepage}
Requires:       fprintd
Requires:       fprintd-pam
# Our private libfprint copy must not "provide" libfprint-2.so.2 to the system.
AutoProv:       no
%global debug_package %{nil}
%global __brp_strip %{nil}
%global _build_id_links none

%description
Patched libfprint (realtek driver) for the Kensington VeriMark IT 2.0 USB-C
(047d:8227) and VeriMark Desktop 2.0 (047d:8228) fingerprint readers, loaded
only by fprintd, and keeps the reader working across suspend.
`sudo fprint-extra enable` turns on fingerprint login for sudo, polkit and
the SDDM/LightDM login screen (off by default).

%install
cp -a %{stage}/. %{buildroot}/

%files
/opt/fprint-extra
%dir /usr/lib/systemd/system/fprintd.service.d
/usr/lib/systemd/system/fprintd.service.d/fprint-extra.conf
/usr/lib/systemd/system-sleep/fprint-extra
/usr/bin/fprint-extra
/usr/share/fprint-extra
%doc /usr/share/doc/fprint-extra
%license /usr/share/licenses/fprint-extra

%post
. /usr/share/fprint-extra/hooks.sh; kf_postinstall

%preun
if [ "$1" -eq 0 ]; then . /usr/share/fprint-extra/hooks.sh; kf_preremove; fi

%postun
if [ "$1" -eq 0 ] && [ -d /run/systemd/system ]; then
    systemctl daemon-reload || :
    timeout 10 systemctl stop fprintd.service 2>/dev/null || systemctl kill -s KILL fprintd.service 2>/dev/null || :
fi
