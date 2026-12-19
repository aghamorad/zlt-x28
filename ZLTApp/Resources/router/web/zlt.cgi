#!/bin/sh
# ZLT X28 web app — the small API behind /zlt.html
#
# Served by the router's own web server and reachable only from the home
# Wi-Fi, exactly like the stock admin page. It runs /usr/bin/vpn, so every
# action here is the same action the Mac app takes.
#
# No password is asked for: the stock panel already trusts anyone on the LAN
# to reach its login page, and this page only does what the Mac app does. It
# cannot change the SIM, the APN, the Wi-Fi, or the firmware.
#
# Two rules this file learned the hard way:
#   1. Every call to /usr/bin/vpn is wrapped in `timeout`. A wedged engine must
#      read as "busy", never as a page that hangs forever.
#   2. `vpn awg status` is read ONCE per request. It used to be called five
#      times, each one doing a live internet lookup, and the page took 16
#      seconds — longer than any browser or app would wait.

export PATH=/usr/sbin:/usr/bin:/sbin:/bin
export LC_ALL=C

QS="${QUERY_STRING:-}"
CONF=/etc/amneziawg/awg0.conf
SB_DIR=/data/zltx28/singbox
SB_LINKS=$SB_DIR/links
SB_SUBS=$SB_DIR/subs
SB_BIN=/data/zltx28/bin/sing-box
WEB_VERSION=8
TMP=/tmp/zlt-web.$$

trap 'rm -f "$TMP"* 2>/dev/null' EXIT

param() {
    printf '%s' "$QS" | tr '&' '\n' | sed -n "s/^$1=//p" | head -n 1
}

# Percent-decode the little we accept.
urldecode() {
    printf '%b' "$(printf '%s' "$1" | sed 's/+/ /g; s/%/\\x/g')"
}

header() {
    printf 'Content-Type: application/json; charset=utf-8\r\n'
    printf 'Cache-Control: no-store\r\n'
    printf 'Connection: close\r\n\r\n'
}

# Escape a string for a JSON value. Busybox tr/sed only.
esc() {
    printf '%s' "$1" | tr '\n\r\t' '   ' | sed 's/\\/\\\\/g; s/"/\\"/g'
}

reply() {   # reply <ok:true|false> <message> [extra-json]
    header
    if [ -n "$3" ]; then
        printf '{"ok":%s,"say":"%s",%s}\n' "$1" "$(esc "$2")" "$3"
    else
        printf '{"ok":%s,"say":"%s"}\n' "$1" "$(esc "$2")"
    fi
}

fail() { reply false "$1"; }

valid_name() {
    case "$1" in
        ""|-|*[!A-Za-z0-9_-]*) return 1 ;;
    esac
    return 0
}

# A name that is safe to put in a file name, taken from whatever the browser
# sent or from the config's own server address.
clean_name() {
    printf '%s' "$1" | tr 'A-Z' 'a-z' \
        | sed 's/[^a-z0-9_-]/-/g; s/^-*//; s/-*$//' | cut -c1-40
}

# Read at most 200 KB of POST body into a file. No CONTENT_LENGTH, no read.
read_body() {   # read_body <path>
    len=${CONTENT_LENGTH:-0}
    case "$len" in
        ""|*[!0-9]*) len=0 ;;
    esac
    [ "$len" -gt 200000 ] && len=200000
    [ "$len" -gt 0 ] || return 1
    dd bs=1 count="$len" of="$1" 2>/dev/null
    [ -s "$1" ]
}

# ---------------------------------------------------------------- engine reads

vpn_out() { timeout 12 /usr/bin/vpn "$@" 2>/dev/null; }

awg_text() {   # one bounded read of the whole engine status
    [ -n "$AWG_CACHE" ] || AWG_CACHE=$(vpn_out awg status)
    printf '%s\n' "$AWG_CACHE"
}

field() {   # field <key-prefix> — "daemon", "config", "kill", "split", "exit IP"
    awg_text | sed -n "s/^$1 *: *//p" | head -n 1
}

awg_is_on()  { [ "$(field daemon)" = "running" ]; }
awg_active() { field config; }
awg_exit()   { field "exit IP"; }

sb_text() {
    [ -n "$SB_CACHE" ] || SB_CACHE=$(timeout 10 /usr/bin/vpn sb status quick 2>/dev/null)
    printf '%s\n' "$SB_CACHE"
}
sb_is_on() { sb_text | grep -q '^daemon *: *running'; }
sb_active() { sb_text | sed -n 's/^link *: *//p' | head -n 1; }

engine_present() {
    [ -x /usr/bin/amneziawg-go ] || [ -x /data/zltx28/bin/amneziawg-go ] \
        || [ -x /usr/bin/vpn ]
}

# ---------------------------------------------------------------- status

configs_json() {
    out=""
    for f in "$CONF".*; do
        [ -f "$f" ] || continue
        n=${f##*.}
        [ "$n" = current ] && continue
        case "$n" in disabled-*|*.disabled-*) continue ;; esac
        ep=$(awk -F' *= *' 'tolower($1)=="endpoint" {print $2; exit}' "$f")
        [ -n "$ep" ] || ep="no address in this file"
        out="$out{\"name\":\"$(esc "$n")\",\"endpoint\":\"$(esc "$ep")\"},"
    done
    printf '%s' "${out%,}"
}

links_json() {
    out=""
    for f in "$SB_LINKS"/*.json; do
        [ -f "$f" ] || continue
        n=${f##*/}
        case "$n" in *.test.json) continue ;; esac
        n=${n%.json}
        sub=$(cat "$SB_LINKS/$n.sub" 2>/dev/null)
        raw=$(cat "$SB_LINKS/$n.link" 2>/dev/null)
        out="$out{\"name\":\"$(esc "$n")\",\"sub\":\"$(esc "$sub")\",\"link\":\"$(esc "$raw")\"},"
    done
    printf '%s' "${out%,}"
}

subs_json() {
    out=""
    for f in "$SB_SUBS"/*.url; do
        [ -f "$f" ] || continue
        n=${f##*/}
        n=${n%.url}
        url=$(cat "$f" 2>/dev/null)
        out="$out{\"name\":\"$(esc "$n")\",\"url\":\"$(esc "$url")\"},"
    done
    printf '%s' "${out%,}"
}

status_json() {
    AWG_CACHE=$(vpn_out awg status)
    SB_CACHE=$(vpn_out sb status quick)
    on=0; awg_is_on && on=1
    sb=0; sb_is_on && sb=1
    awg_routed=0; printf '%s\n' "$AWG_CACHE" | grep -Eq '^route *: default( .* )?dev awg0( |$)' && awg_routed=1
    sb_routed=0; printf '%s\n' "$SB_CACHE" | grep -Eq '^route *: default( .* )?dev sb0( |$)' && sb_routed=1
    wanted=0; [ "$(field wanted)" = "on" ] && wanted=1
    sp=0; [ "$(field split)" = "on" ] && sp=1
    kl=0; [ "$(field kill)" = "on" ] && kl=1
    active=$(awg_active)
    sblink=$(sb_active)
    exitip=$(awg_exit)
    [ -n "$exitip" ] || exitip="-"

    header
    printf '{"awg":{"on":%s,"routed":%s,"config":"%s","exit":"%s"},' "$on" "$awg_routed" "$(esc "$active")" "$(esc "$exitip")"
    printf '"sb":{"on":%s,"routed":%s,"link":"%s"},' "$sb" "$sb_routed" "$(esc "$sblink")"
    printf '"split":%s,"kill":%s,"wanted":%s,"web":%s,"engine":%s,' "$sp" "$kl" "$wanted" "$WEB_VERSION" \
        "$(engine_present && echo 1 || echo 0)"
    printf '"configs":[%s],"links":[%s],"subs":[%s]}\n' \
        "$(configs_json)" "$(links_json)" "$(subs_json)"
}

# The cheapest possible "is the engine here?" — no engine call at all, so it
# answers even while the tunnel is mid-restart. The Mac app uses this to know a
# router is already set up without waiting on a full status read.
quick_json() {
    on=0; [ -S /var/run/amneziawg/awg0.sock ] && on=1
    header
    printf '{"ok":true,"engine":%s,"tunnel":%s,"web":%s,"configs":[%s],"links":[%s],"subs":[%s]}\n' \
        "$(engine_present && echo 1 || echo 0)" "$on" "$WEB_VERSION" \
        "$(configs_json)" "$(links_json)" "$(subs_json)"
}

# ---------------------------------------------------------------- actions

add_config() {
    body=$TMP.conf
    read_body "$body" || { fail "Nothing arrived. Paste the config text again."; return; }
    if ! grep -q '^\[Interface\]' "$body" || ! grep -qi '^PrivateKey *=' "$body"; then
        fail "That is not a WireGuard or AmneziaWG config. It must contain [Interface] and PrivateKey."
        return
    fi
    if ! grep -qi '^\[Peer\]' "$body" || ! grep -qi '^Endpoint *=' "$body"; then
        fail "This config has no [Peer] Endpoint line, so there is no server to connect to."
        return
    fi

    name=$(urldecode "$(param name)")
    name=$(clean_name "$name")
    [ -n "$name" ] || name=$(clean_name "$(awk -F' *= *' 'tolower($1)=="endpoint" {print $2; exit}' "$body" | cut -d: -f1)")
    [ -n "$name" ] || name=config
    base=$name; n=2
    while [ -e "$CONF.$name" ]; do name="$base-$n"; n=$((n + 1)); done

    # A config that already exists with the same bytes is a no-op, not a copy.
    for f in "$CONF".*; do
        [ -f "$f" ] || continue
        if cmp -s "$body" "$f"; then
            reply true "That config is already on the router as ${f##*.}." \
                "\"name\":\"$(esc "${f##*.}")\""
            return
        fi
    done

    if cp "$body" "$CONF.$name" && chmod 600 "$CONF.$name"; then
        reply true "Added $name. Press Use to switch to it." "\"name\":\"$(esc "$name")\""
    else
        rm -f "$CONF.$name"
        fail "The router could not save the config. Its storage may be full."
    fi
}

add_link() {
    body=$TMP.body
    read_body "$body" || { fail "Nothing arrived. Paste the share link again."; return; }
    tun=$TMP.json
    test=$TMP.test.json
    if grep -q '^#ZLT-TEST#$' "$body"; then
        awk -v a="$tun" -v b="$test" '
            /^#ZLT-TEST#$/ { part = 1; next }
            part == 0 { print > a }
            part == 1 { print > b }
        ' "$body"
    else
        cp "$body" "$tun"
        rm -f "$test"
    fi
    [ -s "$tun" ] || { fail "That is not a link configuration."; return; }

    raw=$(urldecode "$(param link)")
    sub=$(urldecode "$(param sub)")
    # An identical share link is a no-op. Remember it if this is a new
    # subscription that happens to contain a node already on the router.
    if [ -n "$raw" ] && [ -d "$SB_LINKS" ]; then
        for f in "$SB_LINKS"/*.link; do
            [ -f "$f" ] || continue
            [ "$(cat "$f" 2>/dev/null)" = "$raw" ] || continue
            n=${f##*/}; n=${n%.link}
            reply true "That link is already on the router as $n." \
                "\"name\":\"$(esc "$n")\""
            return
        done
    fi

    name=$(urldecode "$(param name)")
    name=$(clean_name "$name")
    [ -n "$name" ] || name=link
    base=$name; n=2
    while [ -e "$SB_LINKS/$name.json" ]; do name="$base-$n"; n=$((n + 1)); done

    if [ -x "$SB_BIN" ]; then
        chk=$(timeout 15 "$SB_BIN" check -c "$tun" 2>&1)
        if [ $? -ne 0 ]; then
            fail "The link engine rejected that configuration: $(printf '%s' "$chk" | tail -n 2)"
            return
        fi
        if [ -s "$test" ]; then
            chk=$(timeout 15 "$SB_BIN" check -c "$test" 2>&1)
            if [ $? -ne 0 ]; then
                fail "The link engine rejected the test configuration: $(printf '%s' "$chk" | tail -n 2)"
                return
            fi
        fi
    elif ! grep -q '"outbounds"' "$tun"; then
        fail "That is not a link configuration."
        return
    fi

    mkdir -p "$SB_LINKS"
    if cp "$tun" "$SB_LINKS/$name.json"; then
        [ -s "$test" ] && cp "$test" "$SB_LINKS/$name.test.json"
        case "$raw" in
            "://"*|*"://"*) printf '%s\n' "$raw" | cut -c1-4000 > "$SB_LINKS/$name.link" ;;
            *) echo "-" > "$SB_LINKS/$name.link" ;;
        esac
        if [ -n "$sub" ] && valid_name "$sub" && [ -f "$SB_SUBS/$sub.url" ]; then
            printf '%s\n' "$sub" > "$SB_LINKS/$name.sub"
        fi
        reply true "Added $name. Press Use to switch to it." "\"name\":\"$(esc "$name")\""
    else
        rm -f "$SB_LINKS/$name.json" "$SB_LINKS/$name.test.json" \
              "$SB_LINKS/$name.link" "$SB_LINKS/$name.sub"
        fail "The router could not save the link."
    fi
}

add_sub() {
    url=$(urldecode "$(param url)")
    case "$url" in
        http://*|https://*) ;;
        *) fail "A subscription address must start with http:// or https://."; return ;;
    esac
    name=$(urldecode "$(param name)")
    name=$(clean_name "$name")
    if [ -z "$name" ]; then
        name=$(clean_name "$(printf '%s' "$url" | sed 's#^https*://##; s#[:/?].*##')")
    fi
    [ -n "$name" ] || name=sub
    mkdir -p "$SB_SUBS"
    for f in "$SB_SUBS"/*.url; do
        [ -f "$f" ] || continue
        [ "$(cat "$f" 2>/dev/null)" = "$url" ] || continue
        n=${f##*/}; n=${n%.url}
        reply true "That subscription is already saved as $n." \
            "\"name\":\"$(esc "$n")\""
        return
    done
    base=$name; n=2
    while [ -e "$SB_SUBS/$name.url" ]; do name="$base-$n"; n=$((n + 1)); done
    if printf '%s\n' "$url" > "$SB_SUBS/$name.url"; then
        reply true "Subscription $name saved." "\"name\":\"$(esc "$name")\""
    else
        rm -f "$SB_SUBS/$name.url"
        fail "The router could not save the subscription."
    fi
}

fetch_sub_url() {
    url=$(urldecode "$(param url)")
    case "$url" in
        http://*|https://*) ;;
        *) fail "A subscription address must start with http:// or https://."; return ;;
    esac
    f=$TMP.sub
    e=$TMP.sub.err
    curl -fsSL --max-time 25 -A "ZLT-X28" "$url" -o "$f" 2>"$e"
    rc=$?
    if [ "$rc" -ne 0 ] || [ ! -s "$f" ]; then
        msg=$(tail -n 1 "$e" 2>/dev/null)
        [ -n "$msg" ] || msg="no answer from the server"
        fail "The router could not download that subscription: $msg"
        return
    fi
    size=$(wc -c < "$f" | tr -d ' ')
    case "$size" in ''|*[!0-9]*) size=0 ;; esac
    if [ "$size" -gt 1500000 ]; then
        fail "That subscription is too large (over 1.5 MB)."
        return
    fi
    body=$(cat "$f")
    reply true "" "\"body\":\"$(esc "$body")\""
}

delete_sub() {
    name=$(urldecode "$(param name)")
    valid_name "$name" || { fail "That subscription name is not valid."; return; }
    [ -f "$SB_SUBS/$name.url" ] || { fail "No subscription named $name."; return; }
    for f in "$SB_LINKS"/*.sub; do
        [ -f "$f" ] || continue
        [ "$(cat "$f" 2>/dev/null)" = "$name" ] || continue
        n=${f##*/}; n=${n%.sub}
        if [ "$(sb_active)" = "$n" ]; then
            timeout 30 /usr/bin/vpn sb off >/dev/null 2>&1
            rm -f "$SB_DIR/active.json"
            echo "-" > "$SB_DIR/active_name"
        fi
        rm -f "$SB_LINKS/$n.json" "$SB_LINKS/$n.test.json" \
              "$SB_LINKS/$n.link" "$SB_LINKS/$n.sub"
        rm -rf "$SB_DIR/trash/$n"-*
    done
    rm -f "$SB_SUBS/$name.url"
    reply true "$name and its links are deleted from the router."
}

# ---------------------------------------------------------------- dispatch

ACT=$(param act)

# Read up to 50 newest SMS messages saved by the router's own SMS daemon.
# Read-only: never modifies, marks read, or deletes anything on the SIM.
sms_json() {
    dir=/mnt/data/sms/sms_read
    [ -d "$dir" ] || return 0
    first=1
    for id in $(ls "$dir" 2>/dev/null | grep -E '^[0-9]+$' | sort -nr | head -n 50); do
        f="$dir/$id"
        [ -f "$f" ] || continue
        parsed=$(awk '
            function jesc(s) {
                gsub(/\\/, "\\\\", s)
                gsub(/"/, "\\\"", s)
                gsub(/\r/, "", s)
                gsub(/\t/, " ", s)
                return s
            }
            NR == 1 {
                id = $1
                sender = $3
                date = $4 " " $5
                sub(/^[^ ]+ +[^ ]+ +[^ ]+ +[^ ]+ +[^ ]+ ?/, "")
                body = jesc($0)
                next
            }
            { body = body "\\n" jesc($0) }
            END {
                if (id != "")
                    printf "{\"id\":\"%s\",\"sender\":\"%s\",\"date\":\"%s\",\"text\":\"%s\"}",
                        jesc(id), jesc(sender), jesc(date), body
            }
        ' "$f")
        [ -n "$parsed" ] || continue
        if [ "$first" = 1 ]; then first=0; else printf ','; fi
        printf '%s' "$parsed"
    done
}

case "$ACT" in
    status|"")
        status_json
        ;;

    quick)
        quick_json
        ;;

    version)
        header
        printf '{"ok":true,"engine":%s,"web":%s}\n' \
            "$(engine_present && echo 1 || echo 0)" "$WEB_VERSION"
        ;;

    sms)
        header
        printf '{"ok":true,"sms":[%s]}\n' "$(sms_json)"
        ;;

    exit)
        ip=$(timeout 25 /usr/bin/vpn awg exit 2>&1 | sed -n 's/^exit IP *: *//p')
        [ -n "$ip" ] || ip=$awg_exit
        reply true "$ip" "\"exit\":\"$(esc "$ip")\""
        ;;

    add_config|awg_add)
        add_config
        ;;

    add_link|sb_add)
        add_link
        ;;

    sub_add|sub_save)
        add_sub
        ;;

    sub_fetch|fetch_sub)
        fetch_sub_url
        ;;

    sub_delete|sb_del_sub)
        delete_sub
        ;;

    vpn_on|vpn_off|vpn_restart)
        [ "${REQUEST_METHOD:-}" = POST ] && [ "${HTTP_X_ZLT_INTENT:-}" = power ] ||
            { fail "Open the router controls to change VPN power."; exit 0; }
        case "${HTTP_ORIGIN:-}" in
            ""|http://192.168.70.1) ;;
            *) fail "VPN power requests must come from the router controls."; exit 0 ;;
        esac
        verb=${ACT#vpn_}
        target=$(urldecode "$(param engine)")
        case "$verb:$target" in
            off:) target=active ;;
            on:awg|on:sb|restart:active|restart:awg|restart:sb) ;;
            *) fail "Choose a valid VPN profile type."; exit 0 ;;
        esac
        if out=$(timeout 145 /usr/bin/vpn power "$verb" "$target" 2>&1); then
            reply true "$(printf '%s' "$out" | tail -n 1)"
        else
            fail "VPN change not confirmed. $(printf '%s' "$out" | tail -n 1)"
        fi
        ;;
    awg_on)
        out=$(timeout 90 /usr/bin/vpn awg on 2>&1)
        unset AWG_CACHE
        if awg_is_on; then reply true "$(printf '%s' "$out" | tail -n 2)";
        else fail "$(printf '%s' "$out" | tail -n 2)"; fi
        ;;
    awg_off)
        out=$(timeout 60 /usr/bin/vpn awg off 2>&1)
        unset AWG_CACHE
        if awg_is_on; then fail "The tunnel is still on. $(printf '%s' "$out" | tail -n 1)";
        else reply true "The VPN is off. Traffic goes straight out through the carrier."; fi
        ;;
    awg_use)
        name=$(urldecode "$(param name)")
        valid_name "$name" || { fail "That config name is not valid."; exit 0; }
        [ -f "$CONF.$name" ] || { fail "No config named $name."; exit 0; }
        was_on=0; awg_is_on && was_on=1
        out=$(timeout 20 /usr/bin/vpn awg use "$name" 2>&1)
        if [ "$was_on" = 1 ]; then out="$out; $(timeout 90 /usr/bin/vpn awg restart 2>&1 | tail -n 1)"; fi
        reply true "$(printf '%s' "$out" | tail -n 2)"
        ;;
    awg_rename)
        old=$(urldecode "$(param old)")
        new=$(urldecode "$(param new)")
        valid_name "$old" || { fail "The current config name is not valid."; exit 0; }
        valid_name "$new" || { fail "Use letters, digits, - or _ only."; exit 0; }
        [ -f "$CONF.$old" ] || { fail "No config named $old."; exit 0; }
        [ "$old" = "$new" ] && { reply true "$old kept its name."; exit 0; }
        [ ! -e "$CONF.$new" ] || { fail "There is already a config named $new."; exit 0; }
        if mv "$CONF.$old" "$CONF.$new" 2>/dev/null; then
            reply true "$old is now called $new."
        else
            fail "Could not rename $old."
        fi
        ;;
    awg_delete)
        name=$(urldecode "$(param name)")
        valid_name "$name" || { fail "That config name is not valid."; exit 0; }
        [ -f "$CONF.$name" ] || { fail "No config named $name."; exit 0; }
        if [ "$(awg_active)" = "$name" ]; then
            timeout 60 /usr/bin/vpn awg off >/dev/null 2>&1
            rm -f "$CONF"
        fi
        rm -f "$CONF.$name" "$CONF.$name".disabled-*
        reply true "$name is deleted from the router."
        ;;
    split_on)
        out=$(timeout 40 /usr/bin/vpn split on 2>&1)
        reply true "$(printf '%s' "$out" | tail -n 1)"
        ;;
    split_off)
        out=$(timeout 20 /usr/bin/vpn split off 2>&1)
        reply true "$(printf '%s' "$out" | tail -n 1)"
        ;;
    kill_on)
        out=$(timeout 20 /usr/bin/vpn kill on 2>&1)
        reply true "$(printf '%s' "$out" | tail -n 1)"
        ;;
    kill_off)
        out=$(timeout 20 /usr/bin/vpn kill off 2>&1)
        reply true "$(printf '%s' "$out" | tail -n 1)"
        ;;
    sb_on)
        out=$(timeout 120 /usr/bin/vpn sb on 2>&1)
        unset SB_CACHE
        if sb_is_on; then reply true "$(printf '%s' "$out" | tail -n 1)";
        else fail "$(printf '%s' "$out" | tail -n 2)"; fi
        ;;
    sb_off)
        if out=$(timeout 60 /usr/bin/vpn sb off 2>&1); then
            reply true "$(printf '%s' "$out" | tail -n 1)"
        else
            fail "Could not stop the link tunnel. $(printf '%s' "$out" | tail -n 1)"
        fi
        ;;
    sb_use)
        name=$(urldecode "$(param name)")
        valid_name "$name" || { fail "That link name is not valid."; exit 0; }
        [ -f "$SB_LINKS/$name.json" ] || { fail "No link named $name."; exit 0; }
        was_on=0; sb_is_on && was_on=1
        out=$(timeout 30 /usr/bin/vpn sb use "$name" 2>&1)
        if [ "$was_on" = 1 ]; then out="$out; $(timeout 120 /usr/bin/vpn sb restart 2>&1 | tail -n 1)"; fi
        reply true "$(printf '%s' "$out" | tail -n 2)"
        ;;
    sb_delete)
        name=$(urldecode "$(param name)")
        valid_name "$name" || { fail "That link name is not valid."; exit 0; }
        [ -f "$SB_LINKS/$name.json" ] || { fail "No link named $name."; exit 0; }
        if [ "$(sb_active)" = "$name" ]; then
            timeout 30 /usr/bin/vpn sb off >/dev/null 2>&1
            rm -f "$SB_DIR/active.json"
            echo "-" > "$SB_DIR/active_name"
        fi
        rm -f "$SB_LINKS/$name.json" "$SB_LINKS/$name.test.json" \
              "$SB_LINKS/$name.link" "$SB_LINKS/$name.sub"
        rm -rf "$SB_DIR/trash/$name"-*
        reply true "$name is deleted from the router."
        ;;

    *)
        fail "Unknown action."
        ;;
esac
