# shellcheck shell=sh
# Shared package-manager hook bodies (sourced by the per-format scripts).
kf_postinstall() {
    if [ -x /usr/bin/fprint-extra ]; then
        /usr/bin/fprint-extra _postinstall || true
    fi
}
kf_preremove() {
    if [ -x /usr/bin/fprint-extra ]; then
        /usr/bin/fprint-extra _preremove || true
    fi
}
kf_postremove() {
    if [ -d /run/systemd/system ]; then
        systemctl daemon-reload || true
        timeout 10 systemctl stop fprintd.service 2>/dev/null \
            || systemctl kill -s KILL fprintd.service 2>/dev/null || true
    fi
}
