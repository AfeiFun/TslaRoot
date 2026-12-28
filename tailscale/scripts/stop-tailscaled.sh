#!/bin/sh
set -eu
RUN=/run/thirdparty/tailscale
PIDFILE="$RUN/tailscaled.pid"
SOCK="$RUN/tailscaled.sock"

if [ -f "$PIDFILE" ]; then
    OLD_PID=$(cat "$PIDFILE" 2>/dev/null || true)
    if [ -n "$OLD_PID" ] && kill -0 "$OLD_PID" 2>/dev/null; then
        kill -TERM "$OLD_PID" 2>/dev/null || true
        i=0
        while kill -0 "$OLD_PID" 2>/dev/null && [ "$i" -lt 20 ]; do
            i=$((i + 1))
            sleep 0.25 2>/dev/null || sleep 1
        done
        kill -KILL "$OLD_PID" 2>/dev/null || true
    fi
fi
if command -v pkill >/dev/null 2>&1; then
    pkill -f "$RUN/bin/tailscaled" 2>/dev/null || true
fi
rm -f "$PIDFILE" "$SOCK" 2>/dev/null
echo "[tailscale] stopped"
