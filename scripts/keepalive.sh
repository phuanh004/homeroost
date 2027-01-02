#!/bin/bash
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
export LC_ALL=C
unset PERL5LIB PERL5OPT PERLLIB
umask 022
label=dev.anhpham.homeroost.apns
dir="/private/var/db/$label"
plist="/Library/LaunchDaemons/$label.plist"
anchor=com.apple/homeroost-apns
job="system/$label"
source_dir="$(cd "$(dirname "$0")" && pwd)"

kill_switch_active() {
    [[ -e /tmp/homeroost.disable || "${HOMEROOST_DISABLE:-}" == 1 ]]
}

validate_idle() {
    local idle="$1"
    if [[ ! "$idle" =~ ^([3-5][0-9]|60)$ ]]; then
        echo "Idle time must be 30 through 60 seconds." >&2
        exit 2
    fi
}

is_root_only() {
    local path="$1" uid perm
    [[ -e "$path" && ! -L "$path" ]] || return 1
    read -r uid perm < <(stat -f '%u %Lp' "$path") || return 1
    [[ "$uid" == 0 && "$perm" =~ ^[0-7]+$ && $((8#$perm & 8#022)) -eq 0 ]]
}

running() {
    launchctl print "$job" 2>/dev/null | grep -E '^[[:space:]]*state = running$' >/dev/null
}

status() {
    if running && [[ -f "$dir/ready" && -f "$dir/status" ]]; then
        cat "$dir/status"
    elif [[ -f "$plist" || -d "$dir" ]]; then
        if kill_switch_active; then
            echo "APNs keepalive paused by kill switch. Stop to remove."
        else
            echo "APNs keepalive inactive or starting. Stop to clean up."
        fi
    else
        echo "APNs keepalive off"
    fi
}

clear_rules() {
    [[ -e "$dir/token" ]] || return 0
    local token boot_id
    boot_id="$(cat "$dir/boot" 2>/dev/null || true)"
    if [[ -n "$boot_id" && "$boot_id" == "$(sysctl -n kern.bootsessionuuid)" && -s "$dir/token" ]]; then
        token="$(cat "$dir/token")"
        [[ "$token" =~ ^[0-9]+$ ]] || return 1
        pfctl -q -a "$anchor" -f /dev/null || return 1
        pfctl -q -X "$token" || return 1
    fi
    rm -f "$dir/token"
}

clear_leftovers() {
    clear_rules
    rm -f "$dir"/{ready,rules,status,status.new,boot,job.plist,job.plist.tmp}
}

route_new_connections_direct() {
    [[ -s "$dir/token" ]] || return 0
    pfctl -q -a "$anchor" -f /dev/null || true
}

finish_relay() {
    trap - EXIT
    route_new_connections_direct
    kill "$relay" 2>/dev/null || true
    wait "$relay" 2>/dev/null || true
    sleep 0.5
    clear_rules
    rm -f "$dir"/{ready,rules,status,status.new,boot}
}

wait_for_pf_anchors() {
    local i
    for ((i=0; i<16; i++)); do
        if kill_switch_active; then
            return 1
        fi
        kill -0 "$relay" 2>/dev/null || return 1
        if pfctl -sr 2>/dev/null | grep -Fq 'anchor "com.apple/*"' &&
           pfctl -sn 2>/dev/null | grep -Fq 'rdr-anchor "com.apple/*"'; then
            return 0
        fi
        sleep 0.5
    done
    echo "PF com.apple/* wildcard anchors unavailable" >&2
    return 1
}

supervise() {
    local idle="$1" i
    validate_idle "$idle"
    cd "$dir"
    clear_leftovers
    if kill_switch_active; then
        echo "HomeRoost kill switch is active." >&2
        exit 0
    fi
    /usr/bin/perl ./apns-relay.pl "$idle" &
    relay=$!
    trap 'exit 0' INT TERM HUP
    trap finish_relay EXIT
    for ((i=0; i<50; i++)); do
        [[ -f status ]] && break
        kill -0 "$relay"
        sleep 0.1
    done
    [[ -f status ]]
    # Root only, so the worker (nobody) is not redirected to itself; existing connections keep their route.
    cat > rules <<'PF'
rdr pass on lo0 inet proto tcp from any to 17.0.0.0/8 port 5223 -> 127.0.0.1 port 15223
pass out quick on ! lo0 route-to lo0 inet proto tcp from any to 17.0.0.0/8 port 5223 user root flags S/SA keep state
PF
    pfctl -qn -a "$anchor" -f rules
    wait_for_pf_anchors
    if [[ -n "$(pfctl -a "$anchor" -sr 2>/dev/null || true)" ||
          -n "$(pfctl -a "$anchor" -sn 2>/dev/null || true)" ]]; then
        echo "PF anchor already in use" >&2
        exit 1
    fi
    umask 077
    sysctl -n kern.bootsessionuuid > boot
    pfctl -E 2>&1 | awk '/Token/ {print $NF}' > token
    grep -Eq '^[0-9]+$' token
    pfctl -q -a "$anchor" -f rules
    touch ready
    wait "$relay"
}

stop() {
    local i
    if launchctl print "$job" >/dev/null 2>&1; then
        if ! launchctl bootout "$job" && launchctl print "$job" >/dev/null 2>&1; then
            echo "Could not unload the APNs relay. Retry Stop." >&2
            return 1
        fi
        for ((i=0; i<30; i++)); do
            launchctl print "$job" >/dev/null 2>&1 || break
            sleep 0.1
        done
    fi
    rm -f "$plist"
    [[ -d "$dir" ]] || return 0
    for ((i=0; i<80; i++)); do
        [[ ! -e "$dir/token" && ! -e "$dir/ready" ]] && break
        sleep 0.1
    done
    clear_rules
    rm -f "$dir"/{apns-relay.pl,keepalive.sh,job.plist,job.plist.tmp,token,ready,rules,status,status.new,boot,error}
    rmdir "$dir"
}

start() {
    local idle="$1" i
    validate_idle "$idle"
    if kill_switch_active; then
        echo "HomeRoost kill switch is active." >&2
        exit 1
    fi
    if [[ -e "$dir" || -e "$plist" ]] || launchctl print "$job" >/dev/null 2>&1; then
        status
        echo "Stop the current session before starting another." >&2
        exit 1
    fi
    is_root_only "$(dirname "$dir")" || { echo "Unsafe parent directory" >&2; exit 1; }
    [[ -d /Library/LaunchDaemons ]] || install -d -o root -g wheel -m 755 /Library/LaunchDaemons
    is_root_only /Library/LaunchDaemons || { echo "Unsafe /Library/LaunchDaemons directory" >&2; exit 1; }
    install -d -o root -g wheel -m 755 "$dir"
    trap 'stop' EXIT
    install -o root -g wheel -m 644 "$source_dir/apns-relay.pl" "$source_dir/keepalive.sh" "$dir/"
    /usr/bin/perl -c "$dir/apns-relay.pl"
    : > "$dir/error"
    chown root:wheel "$dir/error"
    chmod 600 "$dir/error"
    cat > "$dir/job.plist.tmp" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>Label</key><string>$label</string>
<key>ProgramArguments</key><array>
<string>/bin/bash</string><string>$dir/keepalive.sh</string>
<string>supervise</string><string>$idle</string>
</array>
<key>RunAtLoad</key><true/>
<key>StandardErrorPath</key><string>$dir/error</string>
</dict></plist>
PLIST
    plutil -lint "$dir/job.plist.tmp" >/dev/null
    install -o root -g wheel -m 644 "$dir/job.plist.tmp" "$plist"
    rm -f "$dir/job.plist.tmp"
    launchctl enable "$job" 2>/dev/null || true
    launchctl bootstrap system "$plist"
    for ((i=0; i<100; i++)); do
        if [[ -f "$dir/ready" ]] && running; then
            trap - EXIT
            status
            return
        fi
        sleep 0.1
    done
    cat "$dir/error" >&2
    echo "APNs keepalive failed to start." >&2
    exit 1
}

restart() {
    local idle="$1"
    validate_idle "$idle"
    if kill_switch_active; then
        echo "HomeRoost kill switch is active." >&2
        exit 1
    fi
    stop
    start "$idle"
}

if [[ "${1:-}" == status ]]; then
    status
    exit 0
fi
[[ $EUID == 0 ]] || { echo "Use sudo to start or stop keepalive." >&2; exit 1; }
case "${1:-}" in
    start) start "${2:-45}" ;;
    restart) restart "${2:-45}" ;;
    stop) stop; status ;;
    supervise)
        [[ "$source_dir" == "$dir" ]] || exit 1
        is_root_only "$(dirname "$dir")" || { echo "Unsafe parent directory" >&2; exit 1; }
        is_root_only "$dir" || { echo "Unsafe keepalive directory" >&2; exit 1; }
        is_root_only "$dir/keepalive.sh" || { echo "Unsafe keepalive script" >&2; exit 1; }
        is_root_only "$dir/apns-relay.pl" || { echo "Unsafe APNs relay script" >&2; exit 1; }
        supervise "${2:-}" ;;
    *) echo "Usage: $0 start [30-60] | restart [30-60] | status | stop" >&2; exit 2 ;;
esac
