#!/bin/sh
# Execute the production functions with simulated route, daemon and firewall
# commands. This test never controls a network, VPN, process, or real file.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
# Only definitions: the CLI dispatcher must not run while importing.
awk '/^case "\$1" in$/ { exit } { print }' "$ROOT/awg/vpn" | sed '/^exec 1000<&-/d' > "$scratch/definitions"
. "$scratch/definitions"
WANTED_FLAG="$scratch/wanted"
KILL_FLAG="$scratch/kill"
EXIT_CACHE="$scratch/exit-ip"
RESOLV="$scratch/dns"
AMNEZIAWG_FROM_INIT=
SB_FROM_INIT=
INIT="$scratch/no-awg-service"
SB_INIT="$scratch/no-sb-service"
printf '%s\n' 'carrier-resolver' > "$RESOLV.carrier"
BOOT_AWG=disabled
BOOT_SB=disabled
ROUTE="$WAN"
BLOCK=0
AWG=0
SB=0
ROUTE_ERROR=0
LOCK_SB=0
running() { [ "$AWG" = 1 ]; }
sb_running() { [ "$SB" = 1 ]; }
boot_state() { echo "$BOOT_AWG"; }
sb_boot() { echo "$BOOT_SB"; }
pgrep() {
    case "$*" in *amneziawg-go*) [ "$AWG" = 1 ] && echo 2202 ;; *) return 1 ;; esac
}
kill() { case "$*" in 2202) AWG=0 ;; *) return 1 ;; esac; }
ip() {
    case "$1 $2" in
      'route show') printf 'default dev %s\n' "$ROUTE" ;;
      'route replace') [ "$ROUTE_ERROR" = 0 ] || return 1; ROUTE="$5" ;;
      'route del'|'link delete') : ;;
      'link show') return 1 ;;
      *) return 1 ;;
    esac
}
iptables() {
    case "$1" in
      -C) [ "$BLOCK" = 1 ] ;;
      -I) BLOCK=1 ;;
      -D) BLOCK=0 ;;
      -t) : ;;
      *) return 1 ;;
    esac
}
# Unit-test boundary: process manager stop/verify is simulated; all routing,
# policy and CLI decisions below still use the real production functions.
sb_stop() { [ "$LOCK_SB" = 1 ] || SB=0; }
exit_refresh_background() { :; }
check() { "$@" || { echo "FAILED: $*" >&2; exit 1; }; }
expect() { check test "$1" = "$2"; }

set_wanted sb; echo 1 > "$KILL_FLAG"; SB=1; ROUTE="$SB_TUN"; BLOCK=1
kill_enforce; expect "$BLOCK" 0
ROUTE="$WAN"; kill_enforce; expect "$BLOCK" 1
ROUTE="$SB_TUN"; SB=0; kill_enforce; expect "$BLOCK" 1
SB=1; kill_enforce; expect "$BLOCK" 0
set_wanted 1; kill_enforce; expect "$BLOCK" 0
# Stopping inactive AWG must not clobber a routed Links tunnel.
set_wanted sb; off >/dev/null; expect "$ROUTE" "$SB_TUN"; expect "$(wanted_value)" sb
# A split/kill flag is a preference, not the user's current power intent.
BLOCK=1; echo tunnel-resolver > "$RESOLV"; power_off >/dev/null
expect "$ROUTE" "$WAN"; expect "$(wanted_value)" 0; expect "$BLOCK" 0
expect "$SB" 0; expect "$(cat "$KILL_FLAG")" 1
expect "$(cat "$RESOLV")" carrier-resolver
kill_enforce; expect "$BLOCK" 0
power_off >/dev/null; expect "$ROUTE" "$WAN"
# AWG's steady state and failure still obey the protection preference.
set_wanted awg; AWG=1; ROUTE="$TUN"; kill_enforce; expect "$BLOCK" 0
ROUTE="$WAN"; kill_enforce; expect "$BLOCK" 1
# Stopping inactive Links must leave working AWG's shared DNS and route intact.
ROUTE="$TUN"; echo awg-resolver > "$RESOLV"
sb_off >/dev/null; expect "$ROUTE" "$TUN"; expect "$(cat "$RESOLV")" awg-resolver
# Legacy overlap: global Off must stop both, independently of selection.
SB=1; power_off >/dev/null; expect "$AWG" 0; expect "$SB" 0
# A failed engine stop or missing carrier route must never report success.
SB=1; LOCK_SB=1
if power_off >/dev/null; then echo 'FAILED: false success with stuck Links process' >&2; exit 1; fi
LOCK_SB=0; ROUTE_ERROR=1
if power_off >/dev/null; then echo 'FAILED: false success when carrier route cannot be written' >&2; exit 1; fi
# An AWG supervisor retry must not rewrite explicit user Off, even if
# it was invoked before the service disable propagated.
set_wanted 0
AMNEZIAWG_FROM_INIT=1
if on >/dev/null; then echo 'FAILED: AWG retry ignored explicit Off' >&2; exit 1; fi
expect "$(wanted_value)" 0
AMNEZIAWG_FROM_INIT=
# Off can also land inside the healthy Links probe, not just before it.
ROUTE_ERROR=0
set_wanted sb
ip() { case "$1 $2" in 'link show') return 0 ;; 'route replace') echo unexpected-routing >&2; exit 99 ;; *) return 1 ;; esac; }
curl() { set_wanted 0; printf '204'; }
if sb_route >/dev/null; then echo 'FAILED: Links callback overwrote Off during the probe' >&2; exit 1; fi
expect "$(wanted_value)" 0
# Deferred launch/route callbacks must not restore a just-disabled tunnel.
ROUTE_ERROR=0
ip() { case "$1 $2" in 'link show') return 0 ;; 'route replace') echo unexpected-routing >&2; exit 99 ;; *) return 1 ;; esac; }
curl() { printf '204'; }
if sb_route >/dev/null; then echo 'FAILED: stale Links callback succeeded after Off' >&2; exit 1; fi
# Request parsing rejects unknown engines and refuses to switch away from
# a working selection before verifying that the requested profile exists.
SB_BIN="$scratch/sb-binary"
SB_DIR="$scratch/sb-config"
CONF="$scratch/awg.conf"
set_wanted awg
if power_run on sb >/dev/null; then echo 'FAILED: started a missing profile' >&2; exit 1; fi
expect "$(wanted_value)" awg
if power_run restart other >/dev/null; then echo 'FAILED: accepted an unknown engine' >&2; exit 1; fi
expect "$(wanted_value)" awg
# Poisoned carrier DNS backup (pointing at dotbridge 127.0.0.2) must never be
# saved or restored as the carrier resolver.
printf 'nameserver %s\n' "$DOT" > "$RESOLV"
rm -f "$RESOLV.carrier"
save_carrier_resolv
if [ -f "$RESOLV.carrier" ]; then echo 'FAILED: backed up dotbridge as carrier DNS' >&2; exit 1; fi
printf 'nameserver 10.0.0.1\n' > "$RESOLV"
save_carrier_resolv
expect "$(cat "$RESOLV.carrier")" 'nameserver 10.0.0.1'
printf 'nameserver %s\n' "$DOT" > "$RESOLV"
save_carrier_resolv
expect "$(cat "$RESOLV.carrier")" 'nameserver 10.0.0.1'
echo 'Power policy tests passed: both engines, idempotency, kill-policy retention, delayed callback and error cases.'
