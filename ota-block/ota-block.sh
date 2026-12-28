#!/bin/sh
# Tesla MCU2 (Intel ice) OTA blocker.
# Runtime-only and reversible: uses iptables owner rules + runit down; never writes
# to the read-only rootfs or OTA partitions.
# Usage: ota-block.sh on|off|clean|status

PATH=/usr/local/bin:/usr/local/sbin:/usr/sbin:/usr/bin:/sbin:/bin
export PATH

ROOT=""
[ "$(id -u)" = "0" ] || { echo "ERROR: must run as root" >&2; exit 1; }

get_dv() {
    /usr/local/bin/get-local-dv CenterDisplay "$1" 2>/dev/null | tr -d '\r\n'
}

dv_is_true() {
    get_dv "$1" | grep -q "'true'"
}

busy_reason() {
    if dv_is_true GUI_softwareUpdateGatewayInProgress; then
        echo "GUI_softwareUpdateGatewayInProgress=true"
        return 0
    fi
    if dv_is_true GUI_softwareUpdateInstalling; then
        echo "GUI_softwareUpdateInstalling=true"
        return 0
    fi
    st="$(get_dv GUI_softwareUpdateState)"
    case "$st" in
        *InstallStaged*|*InstallInProgress*|*InstallWaitingForReboot*)
            echo "GUI_softwareUpdateState=$st"
            return 0
            ;;
    esac
    if command -v curl >/dev/null 2>&1; then
        if curl -sS --noproxy '*' --connect-timeout 1 --max-time 1 \
            "http://127.0.0.1:20564/gostaged%20status" 2>/dev/null \
            | grep -q "gostaged status=in_progress"; then
            echo "gostaged=in_progress"
            return 0
        fi
        if curl -sS --noproxy '*' --connect-timeout 1 --max-time 1 \
            "http://127.0.0.1:20564/in-syncterm" 2>/dev/null \
            | grep -q "in-syncterm status=true"; then
            echo "in-syncterm=true"
            return 0
        fi
        if curl -sS --noproxy '*' --connect-timeout 1 --max-time 1 \
            "http://127.0.0.1:28496/gostaged%20status" 2>/dev/null \
            | grep -q "gostaged status=in_progress"; then
            echo "trove-gostaged=in_progress"
            return 0
        fi
    fi
    return 1
}

rule_present() {
    iptables -w 2 -C OUTPUT -m owner --uid-owner "$1" ! -o lo ! -d 192.168.90.0/22 -j REJECT >/dev/null 2>&1
}

apply_rules() {
    for uname in updater envoy; do
        uid="$(id -u "$uname" 2>/dev/null || true)"
        [ -n "$uid" ] || continue
        if ! rule_present "$uid"; then
            iptables -w 2 -I OUTPUT 1 -m owner --uid-owner "$uid" \
                ! -o lo ! -d 192.168.90.0/22 -j REJECT 2>/dev/null \
                || echo "WARN: failed to add iptables rule for $uname ($uid)" >&2
        fi
    done
}

remove_rules() {
    for uname in updater envoy; do
        uid="$(id -u "$uname" 2>/dev/null || true)"
        [ -n "$uid" ] || continue
        n=0
        while [ "$n" -lt 5 ]; do
            iptables -w 2 -D OUTPUT -m owner --uid-owner "$uid" \
                ! -o lo ! -d 192.168.90.0/22 -j REJECT >/dev/null 2>&1 || break
            n=$((n + 1))
        done
    done
}

clean_staged() {
    for m in /tmp/newusr /newusr /run/updater/offline; do
        if mountpoint -q "$m" 2>/dev/null; then
            umount -f "$m" >/dev/null 2>&1 || echo "WARN: failed to unmount $m" >&2
        fi
    done
    if dmsetup info offline-package >/dev/null 2>&1; then
        dmsetup remove offline-package >/dev/null 2>&1 \
            || dmsetup remove /dev/mapper/offline-package >/dev/null 2>&1 \
            || echo "WARN: failed to remove offline-package dm mapping" >&2
    fi
    if [ -d /var/spool/ice-updater ]; then
        find /var/spool/ice-updater -mindepth 1 -maxdepth 1 -exec rm -rf -- {} + 2>/dev/null || true
    fi
    if [ -x /usr/local/bin/update-cleanup-tasks ]; then
        /usr/local/bin/update-cleanup-tasks clean_up_partial_secondary_files >/dev/null 2>&1 || true
        /usr/local/bin/update-cleanup-tasks clean_up_intel_bootfs ota-block >/dev/null 2>&1 || true
    fi
    if [ -x /usr/local/bin/update-progress ]; then
        /usr/local/bin/update-progress reset >/dev/null 2>&1 || true
    fi
    /usr/local/bin/sdv GUI_softwareUpdateScheduled false >/dev/null 2>&1 || true
    /usr/local/bin/sdv GUI_softwareUpdateWifiWait false >/dev/null 2>&1 || true
}

status() {
    echo "=== OTA service state ==="
    /sbin/sv status ice-updater updater-envoy gadget-updater 2>&1
    echo "=== OTA firewall rules ==="
    for uname in updater envoy; do
        uid="$(id -u "$uname" 2>/dev/null || true)"
        [ -n "$uid" ] || continue
        if rule_present "$uid"; then
            echo "$uname($uid): BLOCK"
        else
            echo "$uname($uid): no rule"
        fi
    done
    echo "=== updater network connections ==="
    ss -tnp 2>/dev/null | grep -E "ice-updater|updater-envoy" || echo "none"
    echo "=== update DataValues ==="
    for k in GUI_softwareUpdateStatus GUI_softwareUpdateState GUI_softwareUpdateVersion \
             GUI_softwareUpdateProgress GUI_softwareUpdatePackageDownloadProgress \
             GUI_softwareUpdateGatewayInProgress GUI_softwareUpdateInstalling \
             GUI_softwareUpdateScheduled GUI_softwareUpdateWifiWait; do
        printf "%s=" "$k"
        get_dv "$k"
        echo
    done
    echo "=== staged offline ==="
    grep -E "newusr|offline-package" /proc/mounts 2>/dev/null || echo "no offline mount"
    dmsetup ls 2>/dev/null | grep -i offline || echo "no offline dm"
}

cmd="${1:-status}"
case "$cmd" in
    on)
        apply_rules
        reason="$(busy_reason || true)"
        if [ -n "$reason" ]; then
            echo "WARN: updater busy ($reason); firewall rules applied but services/cleanup left untouched"
            status
            exit 0
        fi
        /sbin/sv down ice-updater updater-envoy >/dev/null 2>&1 || true
        sleep 1
        clean_staged
        echo "OTA BLOCK ON"
        status
        ;;
    clean)
        reason="$(busy_reason || true)"
        if [ -n "$reason" ]; then
            echo "ERROR: updater busy ($reason); refusing to clean" >&2
            exit 2
        fi
        clean_staged
        echo "OTA STAGED DATA CLEANED"
        status
        ;;
    off)
        remove_rules
        /sbin/sv up ice-updater updater-envoy >/dev/null 2>&1 || true
        echo "OTA BLOCK OFF"
        status
        ;;
    status)
        status
        ;;
    *)
        echo "Usage: $0 on|off|clean|status" >&2
        exit 2
        ;;
esac
