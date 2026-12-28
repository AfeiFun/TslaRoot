#!/bin/sh
RUN=/run/thirdparty/tailscale
TS="$RUN/bin/ts"
echo "== Tailscale on Tesla MCU2 =="
echo "version  : $(cat /home/thirdparty/tailscale-kit/VERSION 2>/dev/null || echo unknown)"
if [ -f "$RUN/tailscaled.pid" ] && kill -0 "$(cat "$RUN/tailscaled.pid" 2>/dev/null)" 2>/dev/null; then
    echo "process  : running (pid $(cat "$RUN/tailscaled.pid"))"
else
    echo "process  : stopped"
fi
[ -S "$RUN/tailscaled.sock" ] && echo "socket   : OK" || echo "socket   : missing"
echo
"$TS" status 2>&1 | head -n 15
echo
echo "IP       : $("$TS" ip -4 2>/dev/null | head -n 1)"
echo
echo "-- recent log --"
tail -n 12 "$RUN/tailscaled.log" 2>/dev/null || true
