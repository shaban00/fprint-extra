#!/usr/bin/env bash
# PAM tests for `fprint-extra enable/disable`. Runs as root INSIDE a throwaway
# container only (it rewrites /etc/pam.d and creates users). Use
# tests/pam/run-containers.sh from the host instead of running this directly.
#
#   run.sh <arch|debian|fedora>
#
# Expects the repository at /src (read-only) and the 1.0.0 tool at
# /old/fprint-extra. pam_fprintd.so is replaced by a stand-in whose answer is
# set with `finger match|nomatch` and which logs every call.
set -uo pipefail

DISTRO="${1:?usage: run.sh <arch|debian|fedora>}"
SRC=/src
OLD=/old/fprint-extra
NEW=/usr/local/bin/fprint-extra
STATE=/var/lib/fprint-extra/state
FAILS=0

[[ -f /run/.containerenv || -f /.dockerenv ]] || { echo "refusing to run outside a container" >&2; exit 2; }

pass() { printf '  ok    %s\n' "$*"; }
fail() { printf '  FAIL  %s\n' "$*"; FAILS=$((FAILS + 1)); }
check() { local name="$1"; shift; if "$@"; then pass "$name"; else fail "$name"; fi; }
section() { printf '\n== %s\n' "$*"; }

# ---------------------------------------------------------------- setup
setup_arch() {
    pacman -Sy --noconfirm --needed gcc diffutils >/dev/null
    local f
    for f in system-auth system-login sudo sddm polkit-1; do
        install -m644 "$SRC/tests/pam/fixtures/arch/etc/$f" "/etc/pam.d/$f"
    done
    install -m644 "$SRC/tests/pam/fixtures/arch/usr/polkit-1" /usr/lib/pam.d/polkit-1
    install -m644 "$SRC/tests/pam/fixtures/arch/usr/kde-fingerprint" /usr/lib/pam.d/kde-fingerprint
    mkdir -p /var/lib/fprint-extra
    install -m644 "$SRC/tests/pam/fixtures/arch/state" "$STATE"
}

extract_deb_pam() {  # package file...
    local pkg="$1"; shift
    local d; d="$(mktemp -d)"
    (cd "$d" && apt-get download "$pkg" >/dev/null 2>&1 && dpkg-deb -x ./*.deb x) || return 1
    local f; for f in "$@"; do install -m644 "$d/x/etc/pam.d/$f" "/etc/pam.d/$f"; done
    rm -rf "$d"
}

setup_debian() {
    export DEBIAN_FRONTEND=noninteractive
    apt-get update >/dev/null
    apt-get install -y --no-install-recommends gcc libc6-dev libpam0g-dev sudo libpam-fprintd polkitd >/dev/null
    extract_deb_pam sddm sddm
    extract_deb_pam lightdm lightdm
}

setup_fedora() {
    dnf install -y -q gcc diffutils pam-devel sudo polkit fprintd-pam authselect cpio >/dev/null 2>&1
    authselect select local with-fingerprint with-faillock --force >/dev/null
    local d; d="$(mktemp -d)"
    (cd "$d" && dnf download -q sddm >/dev/null && rpm2cpio ./sddm-*.rpm | cpio -id --quiet ./etc/pam.d/sddm)
    install -m644 "$d/etc/pam.d/sddm" /etc/pam.d/sddm
    rm -rf "$d"
}

setup_common() {
    local secdir
    secdir="$(dirname "$(find / -xdev -name pam_unix.so -path '*security*' 2>/dev/null | head -n1)")"
    gcc -shared -fPIC -o "$secdir/pam_fprintd.so" "$SRC/tests/pam/fake_fprintd.c" -lpam
    gcc -o /usr/local/bin/pamtest "$SRC/tests/pam/pamtest.c" -lpam
    install -m755 "$SRC/src/fprint-extra" "$NEW"
    mkdir -p /run/faillock

    local nologin; nologin="$(command -v nologin || echo /usr/sbin/nologin)"
    useradd -m alice && echo 'alice:pw' | chpasswd 2>/dev/null
    useradd -m carol && echo 'carol:pw' | chpasswd 2>/dev/null
    useradd -m -s "$nologin" bob && echo 'bob:pw' | chpasswd 2>/dev/null
    useradd -m dave && usermod -p '' dave
}

# ---------------------------------------------------------------- helpers
finger() { echo "$1" > /run/fake-fprintd.result; }
pt() { : > /run/fake-fprintd.log; pamtest "$@" >/run/pamtest.out 2>&1; }
ok() { pt "$@"; }
no() { ! pt "$@"; }
fp_called() { [[ -s /run/fake-fprintd.log ]]; }
fp_not_called() { [[ ! -s /run/fake-fprintd.log ]]; }

uses_faillock() { grep -rqs 'pam_faillock.so' /etc/pam.d/; }

# faillock counts failures from the shared stack; lock via the password path.
lock_user() {
    local u="$1"
    faillock --user "$u" --reset 2>/dev/null || true
    finger nomatch
    for _ in 1 2 3 4 5; do pt sudo "$u" wrong; done
}
unlock_user() { faillock --user "$1" --reset 2>/dev/null || true; }

failures() { faillock --user "$1" 2>/dev/null | grep -cE '^[0-9]{4}-' ; }

display_manager() { [[ -f /etc/pam.d/sddm ]] && echo sddm || echo lightdm; }

snapshot() {  # dir
    rm -rf "$1"; mkdir -p "$1"; cp -a /etc/pam.d/. "$1/"
    [[ -d /etc/authselect ]] && { mkdir -p "$1.authselect"; cp -a /etc/authselect/. "$1.authselect/"; }
    return 0
}
same_as() {  # dir
    diff -r --no-dereference "$1" /etc/pam.d >/run/diff.out 2>&1 || { sed 's/^/        /' /run/diff.out; return 1; }
    if [[ -d "$1.authselect" ]]; then
        # `authselect enable-feature` appends the feature, so only the order
        # of features in authselect.conf may differ; the generated files must not.
        diff -r --no-dereference --exclude=authselect.conf "$1.authselect" /etc/authselect >/run/diff.out 2>&1 \
            || { sed 's/^/        /' /run/diff.out; return 1; }
        diff <(sort "$1.authselect/authselect.conf") <(sort /etc/authselect/authselect.conf) >/run/diff.out 2>&1 \
            || { sed 's/^/        /' /run/diff.out; return 1; }
    fi
    return 0
}
# Only the per-service files (shared stacks may differ by design).
services_as() {  # dir
    local f
    for f in sudo polkit-1 sddm lightdm; do
        if [[ -e "$1/$f" || -e "/etc/pam.d/$f" ]]; then
            cmp -s "$1/$f" "/etc/pam.d/$f" || { echo "        $f differs"; return 1; }
        fi
    done
}
no_legacy() {  # no 1.0.0 line outside the marked block
    ! grep -qxF \
        -e 'auth       sufficient   pam_fprintd.so' \
        -e 'auth       [success=1 default=ignore]  pam_unix.so try_first_pass nullok' \
        < <(sed '/^# fprint-extra: begin/,/^# fprint-extra: end$/d' "$1")
}
has_block() { grep -qx '# fprint-extra: begin (added by "fprint-extra enable", removed by "fprint-extra disable")' "$1"; }
one_block() { [[ $(grep -c '^# fprint-extra: begin' "$1") -eq 1 && $(grep -c '^# fprint-extra: end$' "$1") -eq 1 ]]; }
show() { printf '    --- %s\n' "$1"; sed -n '/^# fprint-extra: begin/,/^# fprint-extra: end/p' "$1" | sed 's/^/    | /'; }

# A fingerprint must never get in where the right password would not.
not_more_permissive() {  # service user
    local svc="$1" u="$2" pw_ok=0 fp_ok=0
    finger nomatch; pt "$svc" "$u" pw && pw_ok=1
    finger match;   pt "$svc" "$u" wrong && fp_ok=1
    [[ $fp_ok -le $pw_ok ]] || { echo "        $svc/$u: password=$pw_ok fingerprint=$fp_ok"; return 1; }
}

behaviour() {
    local dm; dm="$(display_manager)"
    section "behaviour ($DISTRO)"
    local svc
    for svc in sudo polkit-1; do
        unlock_user alice   # failed fingers count for faillock now
        finger match;   check "$svc: finger alone"                  ok "$svc" alice ""
        check "$svc: finger is asked"                                fp_called
        finger nomatch; check "$svc: no match, right password"       ok "$svc" alice pw
        finger nomatch; check "$svc: no match, wrong password fails" no "$svc" alice wrong
    done
    unlock_user alice
    finger match;   check "$dm: right password"                      ok "$dm" alice pw
    check "$dm: right password does not wait for the finger"         fp_not_called
    finger match;   check "$dm: wrong password, finger still offered" ok "$dm" alice wrong
    check "$dm: finger was asked"                                    fp_called
    finger match;   check "$dm: empty password + finger"             ok "$dm" alice ""
    finger nomatch; check "$dm: empty password, no match fails"      no "$dm" alice ""
    finger match;   check "$dm: passwordless account + finger"       ok "$dm" dave ""
    finger nomatch; pt "$dm" dave "" && pw_ok=1 || pw_ok=0
    finger nomatch; check "$dm: passwordless account without finger: same as the distribution's nullok" \
        test "$pw_ok" -eq "$DAVE_BASELINE"
    check "$dm: password pre-check has no nullok" \
        grep -qx 'auth       \[success=[0-9] default=ignore\]  pam_unix.so try_first_pass' "/etc/pam.d/$dm"

    section "lockout gates ($DISTRO)"
    for svc in sudo polkit-1 "$dm"; do
        check "$svc: nologin shell, finger not more permissive"      not_more_permissive "$svc" bob
        touch /etc/nologin
        check "$svc: /etc/nologin, finger not more permissive"       not_more_permissive "$svc" alice
        rm -f /etc/nologin
        if uses_faillock; then
            lock_user carol
            finger nomatch; check "$svc: locked account, password refused" no "$svc" carol pw
            finger match;   check "$svc: locked account, finger refused"   no "$svc" carol ""
            unlock_user carol
        fi
    done
    if uses_faillock; then
        section "failed fingers count for faillock ($DISTRO)"
        for svc in sudo "$dm"; do
            unlock_user carol; finger nomatch; pt "$svc" carol wrong
            check "$svc: non-matching finger + wrong password = 2 failures" test "$(failures carol)" -eq 2
            unlock_user carol; finger unavail; pt "$svc" carol wrong
            check "$svc: timeout/no prints + wrong password = 1 failure" test "$(failures carol)" -eq 1
            unlock_user carol; finger error; pt "$svc" carol wrong
            check "$svc: device error + wrong password = 1 failure" test "$(failures carol)" -eq 1
            finger match; check "$svc: finger accepted after failures" ok "$svc" carol ""
            check "$svc: accepted finger resets the counter" test "$(failures carol)" -eq 0
            finger unavail; check "$svc: timeout, right password works" ok "$svc" carol pw
            finger error;   check "$svc: device error, right password works" ok "$svc" carol pw
        done
        unlock_user carol
    fi
    if [[ "$DISTRO" == arch ]]; then
        finger match
        check "$dm: nologin shell, finger refused"                   no "$dm" bob ""
        touch /etc/nologin
        check "$dm: /etc/nologin, finger refused"                    no "$dm" alice ""
        rm -f /etc/nologin
    fi
}

# ---------------------------------------------------------------- run
"setup_$DISTRO" || { echo "setup failed"; exit 2; }
setup_common
DM="$(display_manager)"
# Does the distribution let a passwordless account log in at the login
# screen? (compared with the enabled setup later)
finger nomatch
if [[ "$DISTRO" == arch ]]; then
    grep -vxF -e 'auth       sufficient   pam_fprintd.so' \
        -e 'auth       [success=1 default=ignore]  pam_unix.so try_first_pass nullok' \
        "/etc/pam.d/$DM" > /run/dm.base && cp "/etc/pam.d/$DM" /run/dm.keep && cat /run/dm.base > "/etc/pam.d/$DM"
fi
if pt "$DM" dave ""; then DAVE_BASELINE=1; else DAVE_BASELINE=0; fi
[[ "$DISTRO" == arch ]] && cat /run/dm.keep > "/etc/pam.d/$DM"

if [[ "$DISTRO" == arch ]]; then
    # The fixture is a live 1.0.0 install. Its pristine form: the 1.0.0
    # lines taken out and the polkit-1 copy gone.
    section "1.0.0 configuration (fixture as found)"
    lock_user carol
    finger match
    if pt sudo carol ""; then pass "reproduced: locked account gets into sudo with a finger (1.0.0)"
    else fail "could not reproduce the 1.0.0 faillock bypass"; fi
    unlock_user carol
    if pt sddm bob ""; then pass "reproduced: nologin-shell account passes sddm auth with a finger (1.0.0)"
    else fail "could not reproduce the 1.0.0 pam_shells bypass"; fi
    check "reference kde-fingerprint refuses the nologin shell"     no kde-fingerprint bob ""
    lock_user carol; finger match
    check "reference kde-fingerprint refuses the locked account"    no kde-fingerprint carol ""
    unlock_user carol

    cp -a /etc/pam.d /run/pam-1.0.0
    cp "$STATE" /run/state-1.0.0
    for f in sudo sddm; do
        grep -vxF -e 'auth       sufficient   pam_fprintd.so' \
            -e 'auth       [success=1 default=ignore]  pam_unix.so try_first_pass nullok' \
            "/etc/pam.d/$f" > "/run/$f" && cat "/run/$f" > "/etc/pam.d/$f"
    done
    rm -f /etc/pam.d/polkit-1 "$STATE"
    snapshot /run/pristine

    section "upgrade from 1.0.0 (arch)"
    rm -rf /etc/pam.d && cp -a /run/pam-1.0.0 /etc/pam.d && cp /run/state-1.0.0 "$STATE"
else
    snapshot /run/pristine
    section "upgrade from 1.0.0 ($DISTRO)"
    "$OLD" enable >/dev/null
    check "1.0.0 enable added its lines" grep -qx 'auth       sufficient   pam_fprintd.so' /etc/pam.d/sudo
fi

# A package upgrade runs _postinstall: it must upgrade an enabled 1.0.0 setup.
"$NEW" _postinstall
for f in sudo polkit-1 "$DM"; do
    check "$f: one marked block, no unmarked 1.0.0 lines" one_block "/etc/pam.d/$f"
    check "$f: no leftover 1.0.0 line" no_legacy "/etc/pam.d/$f"
    show "/etc/pam.d/$f"
done
snapshot /run/enabled
"$NEW" enable >/dev/null
check "enable again changes nothing" same_as /run/enabled
behaviour

section "disable restores byte for byte ($DISTRO)"
"$NEW" disable >/dev/null
check "disable after upgrade == pristine" same_as /run/pristine
check "no fprint-extra state left"        test ! -e "$STATE"

"$NEW" enable >/dev/null
check "fresh enable gives the same files as the upgrade" same_as /run/enabled
"$NEW" _preremove >/dev/null
check "package removal (_preremove) == pristine" same_as /run/pristine

section "lock screen only ($DISTRO)"
unlock_user alice
"$NEW" enable >/dev/null
"$NEW" enable --lockscreen-only >/dev/null
check "--lockscreen-only after full: sudo/polkit/login screen files back to pristine" services_as /run/pristine
finger match; check "--lockscreen-only: finger alone refused by sudo" no sudo alice ""
check "--lockscreen-only: sudo does not ask for the finger" fp_not_called
finger nomatch; check "--lockscreen-only: password works for sudo" ok sudo alice pw
check "--lockscreen-only: recorded in state" grep -qx 'scope:lockscreen-only' "$STATE"
"$NEW" enable >/dev/null
check "enable after --lockscreen-only == full setup" same_as /run/enabled
"$NEW" disable >/dev/null
check "disable == pristine" same_as /run/pristine
rm -f /var/lib/fprint-extra/disabled-by-user

section "package install is opt-in ($DISTRO)"
rm -f "$STATE" /var/lib/fprint-extra/disabled-by-user
"$NEW" _postinstall >/dev/null
check "fresh install (_postinstall) changes no PAM file" same_as /run/pristine
"$NEW" enable --lockscreen-only >/dev/null; "$NEW" _postinstall >/dev/null
check "upgrade keeps --lockscreen-only" grep -qx 'scope:lockscreen-only' "$STATE"
check "upgrade with --lockscreen-only adds nothing to sudo/polkit/login" services_as /run/pristine
"$NEW" enable >/dev/null; "$NEW" _postinstall >/dev/null
check "upgrade keeps the full setup" same_as /run/enabled
"$NEW" disable >/dev/null; "$NEW" _postinstall >/dev/null
check "upgrade after disable stays disabled" same_as /run/pristine
rm -f /var/lib/fprint-extra/disabled-by-user

section "edge cases ($DISTRO)"
# A PAM file without a final newline must come back exactly.
cp /etc/pam.d/sudo /run/sudo.orig
printf '%s' "$(cat /etc/pam.d/sudo)" > /etc/pam.d/sudo
cp /etc/pam.d/sudo /run/sudo.noeol
"$NEW" enable >/dev/null; "$NEW" disable >/dev/null
check "file without final newline restored exactly" cmp -s /run/sudo.noeol /etc/pam.d/sudo
cat /run/sudo.orig > /etc/pam.d/sudo
rm -f /var/lib/fprint-extra/disabled-by-user

# pam_fprintd lines the user added by hand are left alone, and kept on disable.
printf 'auth [success=done default=ignore] pam_fprintd.so max-tries=2\n' > /run/hand
cat /run/hand /etc/pam.d/sudo > /run/sudo.hand && cat /run/sudo.hand > /etc/pam.d/sudo
"$NEW" enable >/dev/null
check "hand-made pam_fprintd line: file left unchanged" cmp -s /run/sudo.hand /etc/pam.d/sudo
"$NEW" disable >/dev/null
check "hand-made pam_fprintd line: kept by disable" cmp -s /run/sudo.hand /etc/pam.d/sudo
cat /run/sudo.orig > /etc/pam.d/sudo

# A changed local copy of a vendor file is not deleted by disable.
if [[ -f /usr/lib/pam.d/polkit-1 && ! -f /run/pristine/polkit-1 ]]; then
    "$NEW" enable >/dev/null
    echo '# my change' >> /etc/pam.d/polkit-1
    "$NEW" disable >/dev/null
    check "edited polkit-1 copy kept by disable" grep -qx '# my change' /etc/pam.d/polkit-1
    rm -f /etc/pam.d/polkit-1
fi
rm -f /var/lib/fprint-extra/disabled-by-user

# Only the 3 newest backup folders are kept; anything else there is left alone.
B=/var/lib/fprint-extra/backups
mkdir -p "$B"/20200101-000001 "$B"/20200101-000002 "$B"/20200101-000003 "$B"/20200101-000004 "$B/my-notes"
"$NEW" enable >/dev/null; "$NEW" disable >/dev/null
mapfile -t kept < <(find "$B" -mindepth 1 -maxdepth 1 -type d -name '2*' -printf '%f\n' | sort)
check "only 3 backup folders kept" test "${#kept[@]}" -eq 3
check "the oldest backups were the ones removed" test ! -e "$B/20200101-000002"
check "the newest backup (just made) is kept" test "${kept[2]}" \> 20200101-000004
check "other folders in backups/ are left alone" test -d "$B/my-notes"
rm -rf "$B/my-notes" /var/lib/fprint-extra/disabled-by-user

# State entries outside the managed PAM files are ignored, never deleted.
echo '# keep me' > /etc/fprint-extra-victim
"$NEW" enable >/dev/null
printf '%s\n' 'created:/etc/fprint-extra-victim' 'pam:/etc/fprint-extra-victim' >> "$STATE"
"$NEW" disable >/dev/null
check "disable ignores state entries outside /etc/pam.d/<service>" grep -qx '# keep me' /etc/fprint-extra-victim
check "disable still restored pristine" same_as /run/pristine
rm -f /etc/fprint-extra-victim /var/lib/fprint-extra/disabled-by-user

printf '\n%s: %s\n' "$DISTRO" "$([[ $FAILS -eq 0 ]] && echo 'all tests passed' || echo "$FAILS FAILED")"
[[ $FAILS -eq 0 ]]
