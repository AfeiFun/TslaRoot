#!/bin/sh
# Tesla MCU2 · Tailscale userspace 启动器
# 持久目录在 /home（noexec），运行时复制到 /run 再执行。
set -eu

PERSIST=/home/thirdparty/tailscale-kit
RUN=/run/thirdparty/tailscale
STATE="$PERSIST/state/tailscaled.state"
SOCK="$RUN/tailscaled.sock"
PIDFILE="$RUN/tailscaled.pid"
LOGFILE="$RUN/tailscaled.log"
PORT=41641
PROXY_PORT=1055

mkdir -p "$RUN/bin" "$RUN/tmp" "$PERSIST/state"
chmod 755 "$RUN" 2>/dev/null || true

if [ -f "$PIDFILE" ]; then
    OLD_PID=$(cat "$PIDFILE" 2>/dev/null || true)
    if [ -n "$OLD_PID" ] && kill -0 "$OLD_PID" 2>/dev/null && [ -S "$SOCK" ]; then
        echo "[tailscale] already running (pid $OLD_PID)"
        exit 0
    fi
fi

for b in tailscale tailscaled ts; do
    cp -f "$PERSIST/bin/$b" "$RUN/bin/$b.new"
    chmod 0755 "$RUN/bin/$b.new"
    mv -f "$RUN/bin/$b.new" "$RUN/bin/$b"
done

rm -f "$SOCK" "$PIDFILE" 2>/dev/null
if [ -s "$LOGFILE" ]; then
    [ ! -f "$LOGFILE.1" ] || mv -f "$LOGFILE.1" "$LOGFILE.2"
    mv -f "$LOGFILE" "$LOGFILE.1"
fi
: > "$LOGFILE"

# userspace-networking：不建 TUN、不改车机路由和 DNS。
# 移到 root memory cgroup，避免和 USB/udevd 共用 200MB 限额；保留 isolcpus=1。
setsid sh -c '
    echo $$ > /sys/fs/cgroup/memory/tasks 2>/dev/null || true
    renice -n 0 $$ >/dev/null 2>&1 || true
    exec taskset -c 0,2,3 "$@"
' tailscaled-launcher "$RUN/bin/tailscaled" \
    --statedir="$PERSIST/state" --state="$STATE" \
    --socket="$SOCK" \
    --port="$PORT" \
    --tun=userspace-networking \
    --socks5-server="127.0.0.1:$PROXY_PORT" \
    --outbound-http-proxy-listen="127.0.0.1:$PROXY_PORT" \
    </dev/null >>"$LOGFILE" 2>&1 &

NEW_PID=$!
echo "$NEW_PID" > "$PIDFILE"

i=0
while [ "$i" -lt 60 ]; do
    if [ -S "$SOCK" ] && kill -0 "$NEW_PID" 2>/dev/null; then
        echo "[tailscale] started tailscaled (pid $NEW_PID)"
        exit 0
    fi
    kill -0 "$NEW_PID" 2>/dev/null || break
    i=$((i + 1))
    sleep 0.25 2>/dev/null || sleep 1
done

echo "[tailscale] failed to start tailscaled; log tail:" >&2
tail -n 20 "$LOGFILE" >&2 2>/dev/null || true
exit 1
