#!/bin/sh
# Remove this app's engine and runtime only. Do not remove VPN profiles, SIM,
# APN, Wi-Fi, router firmware, user SSH keys, or unrelated programs.
set -eu
BIN=/usr/bin
DATA=/data/zltx28
INIT=/etc/init.d
WEB=/tzwww
MARKER=$DATA/engine-uninstalled
fail() { echo "FAILED: $*" >&2; exit 1; }

# Exact installed-script fingerprints, not a generic recursive delete.
managed() { { [ ! -e "$1" ] && [ ! -L "$1" ]; } || { [ -f "$1" ] && [ ! -L "$1" ] && grep -Fq "$2" "$1"; }; }
managed "$BIN/vpn" 'WANTED_FLAG=/data/zltx28/wanted' || fail "The vpn command is not this app's copy."
managed "$BIN/vpn-keepalive" '# vpn-keepalive —' || fail "The keepalive is not this app's copy."
managed "$INIT/amneziawg" '# Boot-time persistence for the AmneziaWG tunnel on the ZLT X28.' || fail "Unexpected AmneziaWG startup file."
managed "$INIT/singbox" '# sing-box on the ZLT X28.' || fail "Unexpected Links startup file."
managed "$WEB/cgi-bin/zlt" 'WEB_VERSION=' || fail "Unexpected router control API."
managed "$WEB/zlt.html" 'id="switchBtn"' || fail "Unexpected router control page."
for name in amneziawg-go awgctl uapipush dotbridge sing-box; do
    if [ -L "$BIN/$name" ]; then
        [ "$(readlink "$BIN/$name")" = "$DATA/bin/$name" ] || fail "Unexpected link: $name."
    elif [ -e "$BIN/$name" ]; then
        fail "Unverified legacy system file: $name. Nothing removed."
    fi
done
[ -x "$BIN/vpn" ] || { [ -f "$MARKER" ] && echo ZLT_UNINSTALLED && exit 0; fail 'Engine cannot verify a safe shutdown. Repair first.'; }

# A v6+ engine verifies both processes, the carrier route and kill rules.
case "$("$BIN/vpn" power version 2>/dev/null || :)" in
    6|7) ;;
    *) fail 'Repair this older engine before uninstalling.' ;;
esac
"$BIN/vpn" power off || fail "The VPN could not be verified off. Nothing removed."
"$BIN/vpn" split suspend || fail "Could not clear the split-routing rules."
# The router's own resolver is already restored. Stop our local helper only.
dot_pattern='^(/usr/bin|/data/zltx28/bin)/dotbridge -listen 127[.]0[.]0[.]2:53([[:space:]]|$)'
pids=$(pgrep -f "$dot_pattern" || :)
if [ -n "$pids" ]; then
    kill $pids 2>/dev/null || :
    i=0
    while pgrep -f "$dot_pattern" >/dev/null 2>&1; do
        [ "$i" -lt 5 ] || fail "The local DNS helper is still running."
        i=$((i + 1)); sleep 1
    done
fi
# The sentinel prevents app-level automatic repair, even if later removal is interrupted.
# Mark before removing launchers; a repair must not silently reinstall it.
mkdir -p "$DATA"
: > "$MARKER"
for name in amneziawg-go awgctl uapipush dotbridge sing-box; do
    [ ! -L "$BIN/$name" ] || rm -f "$BIN/$name"
    rm -f "$DATA/bin/$name"
done
rm -f "$INIT/amneziawg" "$INIT/singbox" "$BIN/vpn-keepalive" \
      "$WEB/cgi-bin/zlt" "$WEB/zlt.html" "$BIN/vpn"
sync
echo ZLT_UNINSTALLED
